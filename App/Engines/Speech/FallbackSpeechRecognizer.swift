import Foundation
import FTCore

/// Picks a recognizer per language: SpeechAnalyzer where the OS supports it, otherwise the on-device
/// SFSpeechRecognizer. Some devices and languages only have the older one (e.g. iPhone 12 Pro).
@MainActor
final class FallbackSpeechRecognizer: SpeechRecognizing {
    private let primary: any SpeechRecognizing
    private let fallback: any SpeechRecognizing
    private var active: (any SpeechRecognizing)?
    /// Which recognizer the last session used, for the developer row in Settings (docs/10 12-8).
    private(set) var lastUsed: String?
    /// Diagnostic counts of the last newer-recognizer session (Settings), if it reports them.
    var diagnostics: String? { (active as? DiagnosticReporting)?.diagnosticSummary }
    /// Languages where the newer recognizer returned nothing twice in a row (device bug 2026-12-15:
    /// iPhone 17 heard "안녕" as nothing). The older one is used for them until the app restarts.
    private var silentStreak: [String: Int] = [:]
    private var demoted: Set<String> = []

    enum Choice: String, CaseIterable, Sendable { case automatic, analyzer, legacy }
    /// The user's pick in Settings > Ready on this iPhone ("speech recognition method").
    var choice: Choice = .automatic
    /// Only one-shot sessions (someone meant to speak) count toward handing over to the older
    /// recognizer. Pauses in a long recording are normal and must not demote it.
    var countsSilence = true

    init(primary: any SpeechRecognizing, fallback: any SpeechRecognizing) {
        self.primary = primary
        self.fallback = fallback
    }

    func availability(for language: Language) async -> SpeechAvailability {
        let first = await primary.availability(for: language)
        if first == .ready { return .ready }
        let second = await fallback.availability(for: language)
        if second == .ready { return .ready }
        // Only the newer recognizer can download its model; offer that before giving up.
        return first == .needsDownload ? .needsDownload : second
    }

    func prepare(_ language: Language) async throws {
        try await choose(for: language).prepare(language)
    }

    func start(language: Language) async throws -> AsyncThrowingStream<Transcript, Error> {
        let recognizer = await choose(for: language)
        active = recognizer
        lastUsed = String(describing: type(of: recognizer))
        let stream = try await recognizer.start(language: language)
        guard recognizer === primary else { return stream }
        // Watch whether the newer recognizer produced anything this time.
        return AsyncThrowingStream { continuation in
            let task = Task { @MainActor in
                var heard = false
                do {
                    for try await transcript in stream {
                        if !transcript.text.trimmingCharacters(in: .whitespaces).isEmpty { heard = true }
                        continuation.yield(transcript)
                    }
                    self.record(heard: heard, language: language)
                    continuation.finish()
                } catch {
                    self.record(heard: heard, language: language)
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func record(heard: Bool, language: Language) {
        guard countsSilence else { return }
        if heard {
            silentStreak[language.code] = 0
        } else {
            silentStreak[language.code, default: 0] += 1
            if silentStreak[language.code, default: 0] >= 2 { demoted.insert(language.code) }
        }
    }

    /// Several languages at once only on the newer recognizer, and only when all are installed;
    /// otherwise the usual single-language choice for the first one.
    func start(languages: [Language]) async throws -> AsyncThrowingStream<Transcript, Error> {
        guard let first = languages.first else { throw SpeechRecognitionError.unsupported }
        guard languages.count > 1, choice != .legacy, !demoted.contains(first.code) else {
            return try await start(language: first)
        }
        for language in languages where await primary.availability(for: language) != .ready {
            return try await start(language: first)
        }
        active = primary
        lastUsed = String(describing: type(of: primary))
        return try await primary.start(languages: languages)
    }

    func stop() {
        active?.stop()
    }

    /// Ready beats needs-download: an installed older model works offline right now.
    private func choose(for language: Language) async -> any SpeechRecognizing {
        switch choice {
        case .analyzer: return primary
        case .legacy: return fallback
        case .automatic: break
        }
        if demoted.contains(language.code), await fallback.availability(for: language) == .ready { return fallback }
        let first = await primary.availability(for: language)
        if first == .ready { return primary }
        if await fallback.availability(for: language) == .ready { return fallback }
        return first == .needsDownload ? primary : fallback
    }
}
