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
        static let targetChosen = "pair.target.chosen"
        static let recent = "languages.recent"
        static let preferredEngines = "engines.preferred"
        static let saveHistory = "history.enabled"
        static let autoSpeak = "speech.autoSpeak"
        static let speechRate = "speech.rate"
        static let appearance = "display.appearance"
        static let voices = "speech.voices"
        static let recognizer = "speech.recognizer"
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

    /// Only a target the user picked is remembered over the default. Older installs stored the
    /// default too; without the "chosen" mark it is ignored, which moves them to the new default once.
    var target: Language? {
        get {
            guard defaults.bool(forKey: Key.targetChosen) else { return nil }
            return defaults.string(forKey: Key.target).map(Language.init)
        }
        set {
            defaults.set(newValue?.code, forKey: Key.target)
            defaults.set(newValue != nil, forKey: Key.targetChosen)
        }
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

    /// "automatic", "analyzer" or "legacy" (iOS 26+ only offers the choice).
    var recognizerChoice: String {
        get { defaults.string(forKey: Key.recognizer) ?? "automatic" }
        set { defaults.set(newValue, forKey: Key.recognizer) }
    }

    /// Recording languages, separate from the translate screen. Nil source: auto detect (default).
    var recordingSource: Language? {
        get { defaults.string(forKey: "recording.source").map(Language.init) }
        set { defaults.set(newValue?.code, forKey: "recording.source") }
    }

    var recordingTarget: Language? {
        get { defaults.string(forKey: "recording.target").map(Language.init) }
        set { defaults.set(newValue?.code, forKey: "recording.target") }
    }

    /// AI correction of recordings after the second pass (Apple Intelligence devices). On by default.
    var recordingAICorrection: Bool {
        get { defaults.object(forKey: "recording.aiCorrection") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "recording.aiCorrection") }
    }

    var autoSpeak: Bool {
        get { defaults.bool(forKey: Key.autoSpeak) }
        set { defaults.set(newValue, forKey: Key.autoSpeak) }
    }

    /// Default target = the user's own language (user decision 2026-12-15): the app's UI language,
    /// one of the 12 it ships in; English otherwise. The source starts on auto detect.
    static func defaultTarget(uiLanguage: String?) -> Language {
        userLanguage(uiLanguage: uiLanguage)
    }

    static func userLanguage(uiLanguage: String? = Bundle.main.preferredLocalizations.first) -> Language {
        guard let ui = uiLanguage else { return .english }
        let code = ui.hasPrefix("zh") ? (ui.contains("Hant") || ui.contains("TW") || ui.contains("HK") ? "zh-Hant" : "zh-Hans")
            : String(ui.prefix { $0 != "-" && $0 != "_" })
        return LanguageCatalog.planned.languages.first { $0.code == code } ?? .english
    }

    /// The language a user's own-language input goes to: Korean users → English, everyone else → Korean.
    static func partner(of user: Language) -> Language {
        user == .korean ? .english : .korean
    }
}
