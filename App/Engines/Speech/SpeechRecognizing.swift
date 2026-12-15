import AVFoundation
import Speech
import FTCore

enum SpeechAvailability: Equatable, Sendable {
    case ready
    /// The OS must download the on-device model first (needs network once).
    case needsDownload
    case unsupported
}

enum SpeechRecognitionError: Error, Equatable {
    case permissionDenied
    case unsupported
    case audioUnavailable
}

/// A live transcript: words the recognizer has settled (`finalized`, only ever grows within a
/// session) and words it may still revise (`volatile`).
struct Transcript: Sendable, Equatable {
    var finalized: String = ""
    var volatile: String = ""
    /// With several languages listened to at once: the one this transcript is in.
    var language: Language?

    var text: String {
        [finalized, volatile].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Everything still open to revision (recognizers without mid-session finalization).
    init(volatile: String) { self.volatile = volatile }
    init(finalized: String, volatile: String, language: Language? = nil) {
        self.finalized = finalized
        self.volatile = volatile
        self.language = language
    }
}

/// On-device speech-to-text. Implementations must never fall back to server recognition.
@MainActor
protocol SpeechRecognizing: AnyObject {
    func availability(for language: Language) async -> SpeechAvailability
    func prepare(_ language: Language) async throws
    /// Streams the cumulative transcript (finalized + in-progress text) until `stop()` or an error.
    func start(language: Language) async throws -> AsyncThrowingStream<Transcript, Error>
    /// Listens in several languages at once and streams the one that fits the speech best
    /// (`Transcript.language`). Recognizers that cannot do this listen in the first language.
    func start(languages: [Language]) async throws -> AsyncThrowingStream<Transcript, Error>
    func stop()
}

extension SpeechRecognizing {
    func start(languages: [Language]) async throws -> AsyncThrowingStream<Transcript, Error> {
        guard let first = languages.first else { throw SpeechRecognitionError.unsupported }
        return try await start(language: first)
    }
}

enum SpeechLocale {
    /// Region-qualified locales for speech, where recognizers expect one.
    static func identifier(for language: Language) -> String {
        switch language.code {
        case "ko": "ko-KR"
        case "en": "en-US"
        case "ja": "ja-JP"
        case "zh-Hans": "zh-CN"
        case "zh-Hant": "zh-TW"
        case "es": "es-ES"
        case "fr": "fr-FR"
        case "de": "de-DE"
        case "it": "it-IT"
        case "pt": "pt-BR"
        case "ru": "ru-RU"
        case "ar": "ar-SA"
        case "hi": "hi-IN"
        case "id": "id-ID"
        case "th": "th-TH"
        case "vi": "vi-VN"
        case "tr": "tr-TR"
        case "pl": "pl-PL"
        case "nl": "nl-NL"
        case "uk": "uk-UA"
        case "no": "nb-NO"
        default: withLikelyRegion(language.code)
        }
    }

    /// "da" → "da-DK": recognizers do not match a bare language code (device bug 2026-12-15:
    /// Danish had no microphone because "da" matched no recognizer locale).
    static func withLikelyRegion(_ code: String) -> String {
        let maximal = Locale.Language(identifier: code).maximalIdentifier
        guard let region = Locale.Language(identifier: maximal).region?.identifier else { return code }
        return "\(code)-\(region)"
    }

    /// Whether iOS knows this language for speech at all, but has no on-device model for it yet
    /// (often fixed by adding it under Settings > General > Keyboard > Dictation Languages).
    static func mightNeedDictationLanguage(_ language: Language) -> Bool {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: identifier(for: language))) else { return false }
        return !recognizer.supportsOnDeviceRecognition
    }
}

enum SpeechPermissions {
    /// Asks for microphone and speech recognition on first use. Both are required.
    static func request() async -> Bool {
        let microphone = await AVAudioApplication.requestRecordPermission()
        guard microphone else { return false }
        let status = await speechAuthorization()
        return status == .authorized
    }

    static var isDenied: Bool {
        AVAudioApplication.shared.recordPermission == .denied
            || SFSpeechRecognizer.authorizationStatus() == .denied
    }

    private static func speechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        let current = SFSpeechRecognizer.authorizationStatus()
        guard current == .notDetermined else { return current }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
    }
}

enum AudioSessionController {
    /// One category for both recording and read-aloud so conversation mode never re-routes audio.
    static func activate() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default,
                                options: [.defaultToSpeaker, .allowBluetoothA2DP, .duckOthers])
        try session.setActive(true, options: .notifyOthersOnDeactivation)
    }

    static func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Recognizers that can say what happened in their last session (counts only).
@MainActor
protocol DiagnosticReporting {
    var diagnosticSummary: String { get }
}

/// Picks the best on-device recognizer for this OS.
@MainActor
enum SpeechRecognizerFactory {
    static func make() -> any SpeechRecognizing {
        if #available(iOS 26, *) {
            return FallbackSpeechRecognizer(primary: AnalyzerSpeechRecognizer(), fallback: LegacySpeechRecognizer())
        }
        return LegacySpeechRecognizer()
    }

    /// "SpeechAnalyzer" / "SFSpeechRecognizer", for the developer row in Settings.
    static func describe(_ recognizer: any SpeechRecognizing) -> String {
        if let fallback = recognizer as? FallbackSpeechRecognizer {
            let name = fallback.lastUsed.map(readable) ?? "SpeechAnalyzer → SFSpeechRecognizer"
            return fallback.diagnostics.map { "\(name) (\($0))" } ?? name
        }
        return readable(String(describing: type(of: recognizer)))
    }

    private static func readable(_ typeName: String) -> String {
        typeName.contains("Analyzer") ? "SpeechAnalyzer" : typeName.contains("Legacy") ? "SFSpeechRecognizer" : typeName
    }
}

/// Scripted recognizer for previews and UI tests (the simulator has no microphone pipeline).
@MainActor
final class FakeSpeechRecognizer: SpeechRecognizing {
    var supported: Set<String> = ["ko", "en", "ja"]
    /// Makes the next `start` stream end with an error after this many words (simulates a dropped task).
    var failAfterWords: Int?
    var script: [String: String] = ["ko": "역이 어디에 있나요", "en": "It is five minutes away", "ja": "駅はどこですか"]
    var wordDelay: Duration = .milliseconds(120)
    /// Silence before the first word, to simulate someone who takes a moment to start talking.
    var initialDelay: Duration = .zero
    private var continuation: AsyncThrowingStream<Transcript, Error>.Continuation?
    private var feeder: Task<Void, Never>?

    func availability(for language: Language) async -> SpeechAvailability {
        supported.contains(language.code) ? .ready : .unsupported
    }

    func prepare(_ language: Language) async throws {}

    func start(language: Language) async throws -> AsyncThrowingStream<Transcript, Error> {
        guard supported.contains(language.code) else { throw SpeechRecognitionError.unsupported }
        let words = (script[language.code] ?? "").split(separator: " ").map(String.init)
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: Transcript.self, throwing: Error.self)
        self.continuation = continuation
        let delay = wordDelay
        let initial = initialDelay
        let failAfter = failAfterWords
        failAfterWords = nil
        feeder = Task {
            try? await Task.sleep(for: initial)
            var text = ""
            for (index, word) in words.enumerated() {
                if let failAfter, index == failAfter {
                    continuation.finish(throwing: NSError(domain: "kAFAssistantErrorDomain", code: 1110))
                    return
                }
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                text += text.isEmpty ? word : " " + word
                continuation.yield(Transcript(volatile: text))
            }
        }
        return stream
    }

    /// Tests and UI tests: every language "hears" its script; the first non-empty one wins.
    func start(languages: [Language]) async throws -> AsyncThrowingStream<Transcript, Error> {
        let spoken = languages.first { !(script[$0.code] ?? "").isEmpty } ?? languages.first ?? .english
        let inner = try await start(language: spoken)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await transcript in inner {
                        continuation.yield(Transcript(finalized: transcript.finalized, volatile: transcript.volatile,
                                                      language: spoken))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func stop() {
        feeder?.cancel()
        continuation?.finish()
        continuation = nil
    }
}
