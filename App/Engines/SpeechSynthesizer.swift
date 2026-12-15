import AVFoundation
import FTCore

/// Read-aloud with built-in system voices. Never uses network voices.
@MainActor
@Observable
final class SpeechSynthesizer: NSObject {
    struct Voice: Identifiable, Hashable, Sendable {
        let id: String
        let name: String
        let language: String
        let quality: Int

        var isEnhanced: Bool { quality > AVSpeechSynthesisVoiceQuality.default.rawValue }
    }

    /// The system voice list is slow to query; it is read once, off the main thread, at launch.
    @ObservationIgnored private var voiceCache: [Voice]?

    private let synthesizer = AVSpeechSynthesizer()
    private(set) var speakingText: String?
    /// Slow is for learners and noisy places.
    var isSlow = false
    /// Chosen voice per language code. Read from and written to preferences by the owner.
    var preferredVoices: [String: String] = [:]

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func canSpeak(_ language: Language) -> Bool {
        voice(for: language) != nil
    }

    func toggle(_ text: String, language: Language) {
        if speakingText == text {
            stop()
        } else {
            speak(text, language: language)
        }
    }

    func preloadVoices() async {
        guard voiceCache == nil else { return }
        voiceCache = await Self.loadVoices()
    }

    @concurrent
    private nonisolated static func loadVoices() async -> [Voice] {
        AVSpeechSynthesisVoice.speechVoices().map {
            Voice(id: $0.identifier, name: $0.name, language: $0.language, quality: $0.quality.rawValue)
        }
    }

    private var allVoices: [Voice] {
        if let voiceCache { return voiceCache }
        let loaded = AVSpeechSynthesisVoice.speechVoices().map {
            Voice(id: $0.identifier, name: $0.name, language: $0.language, quality: $0.quality.rawValue)
        }
        voiceCache = loaded
        return loaded
    }

    func speak(_ text: String, language: Language) {
        stop()
        guard let choice = voice(for: language),
              let voice = AVSpeechSynthesisVoice(identifier: choice.id) else { return }
        try? AudioSessionController.activate()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = isSlow ? AVSpeechUtteranceDefaultSpeechRate * 0.75 : AVSpeechUtteranceDefaultSpeechRate
        speakingText = text
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        speakingText = nil
    }

    /// Voices on this device for a language, best quality first.
    func voices(for language: Language) -> [Voice] {
        let prefix = Self.voicePrefix(for: language)
        return allVoices
            .filter { $0.language == prefix || $0.language.hasPrefix(prefix + "-") }
            .sorted { ($0.quality, $0.name) > ($1.quality, $1.name) }
    }

    private func voice(for language: Language) -> Voice? {
        if let id = preferredVoices[language.code], let chosen = allVoices.first(where: { $0.id == id }) {
            return chosen
        }
        // Prefer the main regional voice (en-US over en-AU), then any voice of the language.
        let regional = SpeechLocale.identifier(for: language)
        let prefix = Self.voicePrefix(for: language)
        let best = { (list: [Voice]) in list.max { $0.quality < $1.quality } }
        return best(allVoices.filter { $0.language == regional })
            ?? best(allVoices.filter { $0.language == prefix || $0.language.hasPrefix(prefix + "-") })
    }

    private static func voicePrefix(for language: Language) -> String {
        switch language.code {
        case "zh-Hans": "zh-CN"
        case "zh-Hant": "zh-TW"
        default: language.code
        }
    }
}

extension SpeechSynthesizer: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speakingText = nil }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speakingText = nil }
    }
}
