import Foundation
import os
import UIKit
import FTCore

/// After a recording ends: transcribe the whole file again → AI-correct (where available) →
/// translate → AI-review the translations (where available) → (summary on the detail screen). Live captions stay if any step cannot run, and
/// "Transcribe again" can redo it, also in another language (user decision 2026-12-15).
@MainActor
@Observable
final class RecordingPostProcessor {
    enum Phase: Equatable {
        case waiting
        case transcribing(Double)
        case correcting
        case translating
        case reviewing
        case failed
    }

    static let shared = RecordingPostProcessor()
    private(set) var phases: [UUID: Phase] = [:]
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]

    func phase(of item: RecordingItem) -> Phase? { phases[item.id] }

    func isBusy(_ item: RecordingItem) -> Bool {
        guard let phase = phases[item.id] else { return false }
        return phase != .failed
    }

    /// Runs the second pass. `language` overrides the spoken language ("transcribe again in …").
    func process(_ item: RecordingItem, language: Language? = nil, environment: AppEnvironment) {
        tasks[item.id]?.cancel()
        let id = item.id
        phases[id] = .waiting
        tasks[id] = Task { [weak self] in
            // Keep going for a while if the user leaves the app right after stopping.
            let background = UIApplication.shared.beginBackgroundTask(withName: "recording.secondPass")
            defer { UIApplication.shared.endBackgroundTask(background) }
            await self?.run(item, language: language, environment: environment)
            self?.tasks[id] = nil
        }
    }

    private func run(_ item: RecordingItem, language: Language?, environment: AppEnvironment) async {
        let id = item.id
        let store = environment.recordings
        // Whatever happens, the audio ends up as compact M4A afterwards (it is CAF while recording).
        defer { Task { await store.finalizeAudio(of: item) } }
        guard let url = store.audioURL(for: item) else {
            phases[id] = nil
            return
        }
        let spoken = language ?? Language(item.sourceLanguage)
        // Translation off (same source and target): never switch it on here.
        let wantsTranslation = item.targetLanguage != item.sourceLanguage
        // Meetings switch languages: transcribe in the spoken language and the other one, then keep
        // whichever fits each stretch. A language picked by hand, or a hot device, uses one.
        let other = Language(item.targetLanguage) != spoken ? Language(item.targetLanguage) : Preferences.partner(of: spoken)
        let languages = language != nil || environment.budget.isThrottled ? [spoken] : [spoken, other]
        phases[id] = .transcribing(0)
        let sentences: [FileTranscriber.Sentence]
        do {
            sentences = try await FileTranscriber.transcribe(url: url, languages: languages) { value in
                Task { @MainActor in RecordingPostProcessor.shared.phases[id] = .transcribing(value) }
            }
        } catch FileTranscriber.Failure.unavailable {
            // iOS 18–25: the live captions are the transcript; translate those.
            phases[id] = .translating
            await RecordingTranslator.translateRemaining(item, registry: environment.registry, context: store.context)
            phases[id] = nil
            return
        } catch {
            Self.log.error("second pass failed: \(String(describing: error), privacy: .public)")
            item.secondPassNote = String(describing: error)
            try? store.context.save()
            phases[id] = .failed
            return
        }
        guard !Task.isCancelled else { return }
        guard !sentences.isEmpty else {
            item.secondPassNote = "empty"
            try? store.context.save()
            phases[id] = .failed
            return
        }
        // Replace the live captions, keeping bookmarks on the nearest sentence.
        let bookmarks = item.segments.filter(\.bookmarked).map(\.start)
        var segments = sentences.map { RecordingSegment(start: $0.start, original: $0.text, language: $0.language?.code) }
        for time in bookmarks {
            if let index = segments.indices.min(by: { abs(segments[$0].start - time) < abs(segments[$1].start - time) }) {
                segments[index].bookmarked = true
            }
        }
        // The main spoken language is the one with the most sentences.
        let counts = Dictionary(grouping: segments, by: { $0.language ?? spoken.code }).mapValues(\.count)
        let main = counts.max { $0.value < $1.value }?.key ?? spoken.code
        item.sourceLanguage = main
        if !wantsTranslation {
            item.targetLanguage = main
        } else if item.targetLanguage == main {
            item.targetLanguage = Preferences.partner(of: Language(main)).code
        }
        item.segments = segments
        item.summary = nil
        item.transcriptPass = 1
        item.secondPassNote = nil
        try? store.context.save()

        if environment.preferences.recordingAICorrection, !environment.budget.isThrottled {
            phases[id] = .correcting
            // Corrected per language, so each group is proofread in its own language.
            var corrected = item.segments
            for code in Set(corrected.map { $0.language ?? main }) {
                let language = Language(code)
                guard TranscriptCorrector.canCorrect(language) else { continue }
                let indices = corrected.indices.filter { (corrected[$0].language ?? main) == code }
                let fixes = await TranscriptCorrector.correct(indices.map { corrected[$0].original }, language: language)
                guard !Task.isCancelled else { return }
                for (position, text) in fixes where indices.indices.contains(position) {
                    let index = indices[position]
                    corrected[index].heard = corrected[index].original
                    corrected[index].original = text
                }
            }
            item.segments = corrected
            if corrected.contains(where: \.isAICorrected) { item.transcriptPass = 2 }
            try? store.context.save()
        }

        phases[id] = .translating
        // Every language version, not only the main one.
        await RecordingTranslator.translateRemaining(item, registry: environment.registry, context: store.context)
        guard !Task.isCancelled else { return }
        if environment.preferences.recordingAICorrection, !environment.budget.isThrottled {
            phases[id] = .reviewing
            await reviewTranslations(of: item, main: Language(main))
            try? store.context.save()
        }
        phases[id] = nil
    }

    /// Polishes every language version, one spoken language at a time so each model call sees a
    /// single source language. Sentences edited meanwhile (translation gone or changed) are skipped.
    private func reviewTranslations(of item: RecordingItem, main: Language) async {
        let primary = item.targetLanguage
        for code in item.translationLanguages {
            let target = Language(code)
            let bySource = Dictionary(grouping: item.segments.indices) { index in
                item.segments[index].language.map(Language.init) ?? main
            }
            for (source, indices) in bySource where source != target {
                guard TranslationReviewer.canReview(from: source, to: target) else { continue }
                let rows = indices.compactMap { index -> (id: UUID, pair: TranslationReviewer.Pair)? in
                    let segment = item.segments[index]
                    guard let translation = segment.translation(in: code, primary: primary) else { return nil }
                    return (segment.id, .init(source: segment.original, translation: translation))
                }
                let revisions = await TranslationReviewer.review(rows.map(\.pair), from: source, to: target)
                guard !Task.isCancelled else { return }
                guard !revisions.isEmpty else { continue }
                var segments = item.segments
                for (position, text) in revisions where rows.indices.contains(position) {
                    let row = rows[position]
                    guard let index = segments.firstIndex(where: { $0.id == row.id }),
                          segments[index].original == row.pair.source,
                          segments[index].translation(in: code, primary: primary) == row.pair.translation else { continue }
                    segments[index].setTranslation(text, in: code, primary: primary)
                }
                item.segments = segments
            }
        }
    }

    private static let log = Logger(subsystem: "com.appscape.translator", category: "recording")
}
