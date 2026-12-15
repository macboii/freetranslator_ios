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

/// On-device speech-to-text. Implementations must never fall back to server recognition.
@MainActor
protocol SpeechRecognizing: AnyObject {
    func availability(for language: Language) async -> SpeechAvailability
    func prepare(_ language: Language) async throws
    /// Streams the cumulative transcript (finalized + in-progress text) until `stop()` or an error.
    func start(language: Language) async throws -> AsyncThrowingStream<String, Error>
    func stop()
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
        default: language.code
        }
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

/// Picks the best on-device recognizer for this OS.
@MainActor
enum SpeechRecognizerFactory {
    static func make() -> any SpeechRecognizing {
        if #available(iOS 26, *) {
            return AnalyzerSpeechRecognizer()
        }
        return LegacySpeechRecognizer()
    }
}

/// Scripted recognizer for previews and UI tests (the simulator has no microphone pipeline).
@MainActor
final class FakeSpeechRecognizer: SpeechRecognizing {
    var supported: Set<String> = ["ko", "en", "ja"]
    var script: [String: String] = ["ko": "역이 어디에 있나요", "en": "It is five minutes away", "ja": "駅はどこですか"]
    var wordDelay: Duration = .milliseconds(120)
    /// Silence before the first word, to simulate someone who takes a moment to start talking.
    var initialDelay: Duration = .zero
    private var continuation: AsyncThrowingStream<String, Error>.Continuation?
    private var feeder: Task<Void, Never>?

    func availability(for language: Language) async -> SpeechAvailability {
        supported.contains(language.code) ? .ready : .unsupported
    }

    func prepare(_ language: Language) async throws {}

    func start(language: Language) async throws -> AsyncThrowingStream<String, Error> {
        guard supported.contains(language.code) else { throw SpeechRecognitionError.unsupported }
        let words = (script[language.code] ?? "").split(separator: " ").map(String.init)
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: String.self, throwing: Error.self)
        self.continuation = continuation
        let delay = wordDelay
        let initial = initialDelay
        feeder = Task {
            try? await Task.sleep(for: initial)
            var text = ""
            for word in words {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                text += text.isEmpty ? word : " " + word
                continuation.yield(text)
            }
        }
        return stream
    }

    func stop() {
        feeder?.cancel()
        continuation?.finish()
        continuation = nil
    }
}
