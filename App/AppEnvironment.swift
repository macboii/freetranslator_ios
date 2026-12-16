import SwiftUI
import SwiftData
import FTCore

/// Long-lived app services. UI tests swap in fake engines and an in-memory store.
@MainActor
@Observable
final class AppEnvironment {
    let isUITesting: Bool
    /// App Store screenshots (`-demo`): a clean app with example content and the real engines,
    /// so every translation shown is a real one.
    let isDemo: Bool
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

    /// What this device can take right now (memory and heat); features scale themselves by it.
    private(set) var budget: DeviceBudget
    @ObservationIgnored private var thermalObserver: NSObjectProtocol?
    @ObservationIgnored private var memoryObserver: NSObjectProtocol?

    var appearance: Preferences.Appearance {
        didSet { preferences.appearance = appearance }
    }

    /// Set to open Settings > "Ready on this iPhone" (from a failure alert).
    var showReadiness = false

    /// Which speech recognizer to use; only offered where both exist (iOS 26+).
    var recognizerChoice: FallbackSpeechRecognizer.Choice = .automatic {
        didSet {
            preferences.recognizerChoice = recognizerChoice.rawValue
            (recognizer as? FallbackSpeechRecognizer)?.choice = recognizerChoice
        }
    }

    var canChooseRecognizer: Bool { recognizer is FallbackSpeechRecognizer }

    /// "Switch recognition method": from whatever ran last to the other one.
    func switchRecognizer() {
        let usedNewer = dictation.recognizerName.hasPrefix("SpeechAnalyzer")
        recognizerChoice = usedNewer ? .legacy : .analyzer
    }

    var colorScheme: ColorScheme? {
        switch appearance {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }

    init(isUITesting: Bool, isDemo: Bool = false) {
        LaunchMetrics.trace("environment.begin")
        defer { LaunchMetrics.trace("environment.end") }
        self.isUITesting = isUITesting
        self.isDemo = isDemo
        self.budget = Self.currentBudget()

        let defaults: UserDefaults
        if isUITesting || isDemo, let suite = UserDefaults(suiteName: "ui-testing") {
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
        if isDemo {
            preferences.onboardingDone = true
            preferences.target = DemoContent.target
            preferences.appearance = .light
        }
        self.preferences = preferences
        self.appearance = preferences.appearance


        let container: ModelContainer
        do {
            container = try Persistence.makeContainer(inMemory: isUITesting || isDemo)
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
               MLKitTranslationEngine(defaults: defaults)]
        // FoundationModelsTranslationEngine stays in the codebase for the S3 comparison only.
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
        // UI tests: `-speech-silent` hears nothing, to reach the failure guidance.
        let silent = isUITesting && ProcessInfo.processInfo.arguments.contains("-speech-silent")
        if silent { (recognizer as? FakeSpeechRecognizer)?.script = [:].merging(["ko": "", "en": "", "ja": ""]) { $1 } }
        self.recognizer = recognizer
        let savedChoice = FallbackSpeechRecognizer.Choice(rawValue: preferences.recognizerChoice) ?? .automatic
        (recognizer as? FallbackSpeechRecognizer)?.choice = savedChoice
        // Translate-screen voice ends only on Stop (user decision 2026-12-15).
        self.dictation = isUITesting
            ? Dictation(recognizer: recognizer, ending: .manual, silenceTimeout: .milliseconds(800),
                        startTimeout: silent ? .seconds(1) : nil, requestPermission: { true })
            : Dictation(recognizer: recognizer, ending: .manual)

        recognizerChoice = FallbackSpeechRecognizer.Choice(rawValue: preferences.recognizerChoice) ?? .automatic
        // Wired after every stored property is set.
        let initialBudget = budget
        translate.budget = { [weak self] in self?.budget ?? initialBudget }
        RefineModel.budgetAllowsAI = initialBudget.allowsOnDeviceAI
        if isDemo { Task { await DemoContent.seed(self) } }
    }

    /// A listening session for screens other than the translate home (word lookup, recordings).
    func makeDictation(ending: Dictation.Ending = .onSilence, silenceTimeout: Duration = .milliseconds(1500)) -> Dictation {
        isUITesting
            ? Dictation(recognizer: recognizer, ending: ending, silenceTimeout: .milliseconds(800), requestPermission: { true })
            : Dictation(recognizer: recognizer, ending: ending, silenceTimeout: silenceTimeout)
    }

    /// A fresh conversation between the translate screen's two languages.
    func makeConversation() -> ConversationModel {
        let partner = translate.target
        var me = translate.effectiveSource ?? (partner == .korean ? .english : .korean)
        if me == partner { me = partner == .korean ? .english : .korean }
        // Turns end after a 1 s pause: long enough not to cut people off, short enough to feel live.
        let conversationDictation = isUITesting
            ? Dictation(recognizer: recognizer, silenceTimeout: .milliseconds(800), requestPermission: { true })
            : Dictation(recognizer: recognizer, silenceTimeout: .milliseconds(1000))
        return ConversationModel(me: me, partner: partner, dictation: conversationDictation,
                                 registry: registry, speech: speech, history: history,
                                 defaults: isUITesting ? (UserDefaults(suiteName: "ui-testing") ?? .standard) : .standard)
    }

    /// Fills caches the first screens need, after the first frame so launch stays instant.
    func warmUp() async {
        observeThermalState()
        observeMemoryWarnings()
        await recordings.recoverInterrupted()
        await speech.preloadVoices()
        let target = translate.target
        let source = translate.effectiveSource ?? (target == .korean ? .english : .korean)
        await readiness.load(side: .target, anchor: source, includeAnchor: translate.isAutoDetect)
        await readiness.load(side: .source, anchor: target)
    }

    func updateSpeechSettings(slow: Bool, voices: [String: String]) {
        preferences.speakSlowly = slow
        preferences.voices = voices
        speech.isSlow = slow
        speech.preferredVoices = voices
    }

    /// Memory from the device; heat from iOS. UI tests can force heat with `-heat serious`.
    static func currentBudget() -> DeviceBudget {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-heat"), index + 1 < arguments.count {
            let forced: DeviceBudget.Heat = arguments[index + 1] == "critical" ? .critical : .serious
            return DeviceBudget(memoryBytes: ProcessInfo.processInfo.physicalMemory, heat: forced)
        }
        return DeviceBudget(memoryBytes: ProcessInfo.processInfo.physicalMemory,
                            heat: DeviceBudget.heat(from: ProcessInfo.processInfo.thermalState))
    }

    /// On a memory warning, drop what can be rebuilt (the loaded ML Kit model) so iOS does not end the app.
    func observeMemoryWarnings() {
        guard memoryObserver == nil else { return }
        memoryObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.registry.releaseMemory() }
        }
    }

    func observeThermalState() {
        guard thermalObserver == nil else { return }
        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                let budget = Self.currentBudget()
                self?.budget = budget
                RefineModel.budgetAllowsAI = budget.allowsOnDeviceAI
            }
        }
    }

    static func live() -> AppEnvironment {
        let isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        let isDemo = ProcessInfo.processInfo.arguments.contains("-demo")
        AppTips.configure(isUITesting: isUITesting || isDemo)
        return AppEnvironment(isUITesting: isUITesting, isDemo: isDemo)
    }

    private static func unrecoverableContainer() -> ModelContainer {
        // In-memory creation only fails if the schema itself is invalid, which tests catch.
        preconditionFailure("SwiftData schema is invalid")
    }
}
