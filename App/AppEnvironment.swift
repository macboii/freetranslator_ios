import SwiftUI
import SwiftData
import FTCore

/// Long-lived app services. UI tests swap in fake engines and an in-memory store.
@MainActor
@Observable
final class AppEnvironment {
    let isUITesting: Bool
    let modelContainer: ModelContainer
    let appleBridge: AppleTranslationBridge
    let registry: EngineRegistry
    let preferences: Preferences
    let history: HistoryStore
    let speech: SpeechSynthesizer
    let translate: TranslateModel
    let dictation: Dictation
    let readiness: LanguageReadiness
    let vocabulary: VocabularyStore
    let recordings: RecordingStore
    private let recognizer: any SpeechRecognizing

    var appearance: Preferences.Appearance {
        didSet { preferences.appearance = appearance }
    }

    var colorScheme: ColorScheme? {
        switch appearance {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }

    init(isUITesting: Bool) {
        LaunchMetrics.trace("environment.begin")
        defer { LaunchMetrics.trace("environment.end") }
        self.isUITesting = isUITesting

        let defaults: UserDefaults
        if isUITesting, let suite = UserDefaults(suiteName: "ui-testing") {
            suite.removePersistentDomain(forName: "ui-testing")
            defaults = suite
        } else {
            defaults = .standard
        }
        let preferences = Preferences(defaults: defaults)
        if isUITesting {
            preferences.target = .english
            preferences.onboardingDone = !ProcessInfo.processInfo.arguments.contains("-show-onboarding")
        }
        self.preferences = preferences
        self.appearance = preferences.appearance

        let container: ModelContainer
        do {
            container = try Persistence.makeContainer(inMemory: isUITesting)
        } catch {
            // A broken store must not block translation; fall back to memory for this session.
            container = (try? Persistence.makeContainer(inMemory: true))
                ?? Self.unrecoverableContainer()
        }
        self.modelContainer = container

        let bridge = AppleTranslationBridge()
        self.appleBridge = bridge
        let engines: [any TranslationEngine] = isUITesting
            ? FakeTranslationEngine.uiTestingSet()
            : [AppleTranslationEngine(highFidelity: true, bridge: bridge),
               AppleTranslationEngine(highFidelity: false, bridge: bridge),
               MLKitTranslationEngine(defaults: defaults),
               FoundationModelsTranslationEngine()]
        let registry = EngineRegistry(engines: engines)
        self.registry = registry
        let readiness = LanguageReadiness(registry: registry)
        self.readiness = readiness

        let history = HistoryStore(container: container,
                                   isEnabled: { preferences.saveHistory })
        self.history = history
        self.vocabulary = VocabularyStore(container: container)
        self.recordings = RecordingStore(container: container)
        LaunchMetrics.trace("store+engines")
        let speech = SpeechSynthesizer()
        LaunchMetrics.trace("speech")
        speech.isSlow = preferences.speakSlowly
        speech.preferredVoices = preferences.voices
        self.speech = speech
        self.translate = TranslateModel(registry: registry, preferences: preferences, history: history)

        translate.onDataChanged = { [weak readiness] in readiness?.invalidate() }

        let recognizer: any SpeechRecognizing = isUITesting ? FakeSpeechRecognizer() : SpeechRecognizerFactory.make()
        self.recognizer = recognizer
        self.dictation = isUITesting
            ? Dictation(recognizer: recognizer, silenceTimeout: .milliseconds(800), requestPermission: { true })
            : Dictation(recognizer: recognizer)
    }

    /// A listening session for screens other than the translate home (word lookup, recordings).
    func makeDictation(silenceTimeout: Duration = .milliseconds(1500)) -> Dictation {
        isUITesting
            ? Dictation(recognizer: recognizer, silenceTimeout: .milliseconds(800), requestPermission: { true })
            : Dictation(recognizer: recognizer, silenceTimeout: silenceTimeout)
    }

    /// A fresh conversation between the translate screen's two languages.
    func makeConversation() -> ConversationModel {
        let partner = translate.target
        var me = translate.effectiveSource ?? (partner == .korean ? .english : .korean)
        if me == partner { me = partner == .korean ? .english : .korean }
        let conversationDictation = isUITesting
            ? Dictation(recognizer: recognizer, silenceTimeout: .milliseconds(800), requestPermission: { true })
            : Dictation(recognizer: recognizer)
        return ConversationModel(me: me, partner: partner, dictation: conversationDictation,
                                 registry: registry, speech: speech, history: history,
                                 defaults: isUITesting ? (UserDefaults(suiteName: "ui-testing") ?? .standard) : .standard)
    }

    /// Fills caches the first screens need, after the first frame so launch stays instant.
    func warmUp() async {
        await speech.preloadVoices()
        let target = translate.target
        let source = translate.effectiveSource ?? (target == .korean ? .english : .korean)
        await readiness.load(side: .target, anchor: source)
        await readiness.load(side: .source, anchor: target)
    }

    func updateSpeechSettings(slow: Bool, voices: [String: String]) {
        preferences.speakSlowly = slow
        preferences.voices = voices
        speech.isSlow = slow
        speech.preferredVoices = voices
    }

    static func live() -> AppEnvironment {
        AppEnvironment(isUITesting: ProcessInfo.processInfo.arguments.contains("-ui-testing"))
    }

    private static func unrecoverableContainer() -> ModelContainer {
        // In-memory creation only fails if the schema itself is invalid, which tests catch.
        preconditionFailure("SwiftData schema is invalid")
    }
}
