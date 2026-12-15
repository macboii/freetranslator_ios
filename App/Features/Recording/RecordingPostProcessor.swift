import Foundation
import UIKit
import FTCore

/// After a recording ends: transcribe the whole file again → AI-correct (where available) →
/// translate → (summary on the detail screen). Live captions stay if any step cannot run, and
/// "Transcribe again" can redo it, also in another language (user decision 2026-12-15).
@MainActor
@Observable
final class RecordingPostProcessor {
    enum Phase: Equatable {
        case waiting
        case transcribing(Double)
        case correcting
        case translating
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
        // The in-progress CAF is converted to M4A right after stopping; wait for that.
        for _ in 0..<60 where item.audioFileName?.hasSuffix(".caf") == true {
            try? await Task.sleep(for: .milliseconds(500))
        }
        guard let url = store.audioURL(for: item) else {
            phases[id] = nil
            return
        }
        let spoken = language ?? Language(item.sourceLanguage)
        phases[id] = .transcribing(0)
        let sentences: [FileTranscriber.Sentence]
        do {
            sentences = try await FileTranscriber.transcribe(url: url, language: spoken) { value in
                Task { @MainActor in RecordingPostProcessor.shared.phases[id] = .transcribing(value) }
            }
        } catch FileTranscriber.Failure.unavailable {
            phases[id] = nil   // iOS 18–25: live captions are the transcript
            return
        } catch {
            phases[id] = .failed
            return
        }
        guard !Task.isCancelled, !sentences.isEmpty else {
            phases[id] = sentences.isEmpty ? .failed : nil
            return
        }
        // Replace the live captions, keeping bookmarks on the nearest sentence.
        let bookmarks = item.segments.filter(\.bookmarked).map(\.start)
        var segments = sentences.map { RecordingSegment(start: $0.start, original: $0.text) }
        for time in bookmarks {
            if let index = segments.indices.min(by: { abs(segments[$0].start - time) < abs(segments[$1].start - time) }) {
                segments[index].bookmarked = true
            }
        }
        item.sourceLanguage = spoken.code
        if item.targetLanguage == spoken.code { item.targetLanguage = Preferences.partner(of: spoken).code }
        item.segments = segments
        item.summary = nil
        item.transcriptPass = 1
        try? store.context.save()

        if environment.preferences.recordingAICorrection, !environment.budget.isThrottled,
           TranscriptCorrector.canCorrect(spoken) {
            phases[id] = .correcting
            let fixes = await TranscriptCorrector.correct(segments.map(\.original), language: spoken)
            guard !Task.isCancelled else { return }
            var corrected = item.segments
            for (index, text) in fixes where corrected.indices.contains(index) {
                corrected[index].heard = corrected[index].original
                corrected[index].original = text
            }
            item.segments = corrected
            item.transcriptPass = 2
            try? store.context.save()
        }

        phases[id] = .translating
        await RecordingTranslator.translateRemaining(item, registry: environment.registry, context: store.context)
        phases[id] = nil
    }
}
