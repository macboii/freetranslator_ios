import Foundation
import FTCore

/// Small user settings kept in UserDefaults. Nothing here leaves the device.
@MainActor
final class Preferences {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private enum Key {
        static let source = "pair.source"
        static let target = "pair.target"
        static let recent = "languages.recent"
        static let preferredEngines = "engines.preferred"
        static let saveHistory = "history.enabled"
        static let autoSpeak = "speech.autoSpeak"
        static let speechRate = "speech.rate"
        static let appearance = "display.appearance"
        static let voices = "speech.voices"
        static let onboardingDone = "onboarding.done"
    }

    enum Appearance: String, CaseIterable, Sendable {
        case dark, light, system
    }

    /// Dark by default (product decision); users can switch to light or follow the system.
    var appearance: Appearance {
        get { defaults.string(forKey: Key.appearance).flatMap(Appearance.init) ?? .dark }
        set { defaults.set(newValue.rawValue, forKey: Key.appearance) }
    }

    /// `nil` source means auto detect.
    var source: Language? {
        get { defaults.string(forKey: Key.source).map(Language.init) }
        set { defaults.set(newValue?.code, forKey: Key.source) }
    }

    var target: Language? {
        get { defaults.string(forKey: Key.target).map(Language.init) }
        set { defaults.set(newValue?.code, forKey: Key.target) }
    }

    var recentLanguages: [Language] {
        (defaults.stringArray(forKey: Key.recent) ?? []).map(Language.init)
    }

    func noteRecent(_ language: Language) {
        var codes = defaults.stringArray(forKey: Key.recent) ?? []
        codes.removeAll { $0 == language.code }
        codes.insert(language.code, at: 0)
        defaults.set(Array(codes.prefix(5)), forKey: Key.recent)
    }

    func preferredEngine(for pair: LanguagePair) -> Engine? {
        guard let data = defaults.data(forKey: Key.preferredEngines),
              let map = try? JSONDecoder().decode([String: Engine].self, from: data) else { return nil }
        return map[pair.description]
    }

    func setPreferredEngine(_ engine: Engine?, for pair: LanguagePair) {
        var map: [String: Engine] = [:]
        if let data = defaults.data(forKey: Key.preferredEngines),
           let decoded = try? JSONDecoder().decode([String: Engine].self, from: data) {
            map = decoded
        }
        map[pair.description] = engine
        defaults.set(try? JSONEncoder().encode(map), forKey: Key.preferredEngines)
    }

    func resetPreferredEngines() {
        defaults.removeObject(forKey: Key.preferredEngines)
    }

    var saveHistory: Bool {
        get { defaults.object(forKey: Key.saveHistory) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.saveHistory) }
    }

    var onboardingDone: Bool {
        get { defaults.bool(forKey: Key.onboardingDone) }
        set { defaults.set(newValue, forKey: Key.onboardingDone) }
    }

    var speakSlowly: Bool {
        get { defaults.bool(forKey: Key.speechRate) }
        set { defaults.set(newValue, forKey: Key.speechRate) }
    }

    /// Voice identifier per language code.
    var voices: [String: String] {
        get { defaults.dictionary(forKey: Key.voices) as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: Key.voices) }
    }

    var autoSpeak: Bool {
        get { defaults.bool(forKey: Key.autoSpeak) }
        set { defaults.set(newValue, forKey: Key.autoSpeak) }
    }

    /// First-launch target from the device language: Korean devices translate into English,
    /// everyone else (mostly visitors to Korea) into Korean. The source starts on auto detect.
    static func defaultTarget(deviceLanguage: String?) -> Language {
        deviceLanguage == "ko" ? .english : .korean
    }
}
