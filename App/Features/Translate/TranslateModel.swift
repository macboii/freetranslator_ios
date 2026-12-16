import Foundation
import FTCore

/// State and behavior of the text translation screen (F1, F14).
@MainActor
@Observable
final class TranslateModel {
    enum Phase: Equatable {
        case idle
        case translating
        case done
        /// The pair can be translated after downloading `engine`'s data.
        case needsDownload(Engine)
        case downloading
        case unsupported
        case failed
    }

    struct Alternative: Identifiable, Equatable {
        enum State: Equatable { case loading, done(String), failed }
        let engine: Engine
        var state: State
        var id: Engine { engine }
    }

    // Input
    static let maxInputLength = 5000

    var inputText = "" {
        didSet {
            if inputText.count > Self.maxInputLength {
                inputText = String(inputText.prefix(Self.maxInputLength))
                return
            }
            if inputText != oldValue { scheduleTranslation() }
        }
    }
    /// `nil` means auto detect.
    private(set) var source: Language?
    private(set) var target: Language
    private(set) var detected: Language?

    // Output
    private(set) var phase: Phase = .idle
    private(set) var result: String?
    /// The user's own correction of the result (F1); shown, copied and spoken instead of `result`.
    private(set) var editedResult: String?
    var shownResult: String? { editedResult ?? result }
    private(set) var resultEngine: Engine?
    private(set) var plan: RoutePlan?

    /// The history record for the shown result, used by the favorite button.
    private(set) var currentRecord: TranslationRecord?
    private(set) var isFavorite = false

    // Comparison (F14)
    private(set) var isComparisonOpen = false
    private(set) var alternatives: [Alternative] = []

    private let registry: EngineRegistry
    private let router: EngineRouter
    private let preferences: Preferences
    private let history: HistoryStore?
    private let detector: LanguageDetector
    private let debounce: Duration
    /// Device budget; comparison runs at most `maxComparisonEngines` other engines.
    @ObservationIgnored var budget: () -> DeviceBudget = {
        DeviceBudget(memoryBytes: ProcessInfo.processInfo.physicalMemory, heat: .nominal)
    }

    /// Called after language data is downloaded, so caches can refresh.
    @ObservationIgnored var onDataChanged: (() -> Void)?

    @ObservationIgnored private var translationTask: Task<Void, Never>?
    @ObservationIgnored private var comparisonTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    /// Pair and text of the shown result; re-translating the same thing is a no-op.
    @ObservationIgnored private var translatedKey: String?

    init(registry: EngineRegistry,
         router: EngineRouter = EngineRouter(),
         preferences: Preferences,
         history: HistoryStore?,
         catalog: LanguageCatalog = .planned,
         debounce: Duration = .milliseconds(450)) {
        self.registry = registry
        self.router = router
        self.preferences = preferences
        self.history = history
        self.detector = LanguageDetector(candidates: catalog.languages)
        self.debounce = debounce
        self.source = preferences.source
        self.target = preferences.target ?? Preferences.defaultTarget(uiLanguage: Bundle.main.preferredLocalizations.first)
    }

    /// The user's own language; set by tests.
    var userLanguage: Language = Preferences.userLanguage()

    /// Where this translation actually goes. In auto detect, text already in the target language
    /// (a Korean user typing Korean) goes to the other language instead, for this translation only.
    var resultTarget: Language { currentPair?.target ?? target }

    /// The source actually used: the chosen one, or the detected one in auto mode.
    var effectiveSource: Language? { source ?? detected }

    var isAutoDetect: Bool { source == nil }

    var canCompare: Bool { compareCount > 0 }

    var compareCount: Int { min(plan?.alternatives.count ?? 0, budget().maxComparisonEngines) }

    var canFavorite: Bool { currentRecord != nil }

    /// The pair of the shown result, for saving to vocabulary.
    var resultPair: LanguagePair? { result == nil ? nil : currentPair }

    func applyEdit(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        editedResult = trimmed.isEmpty || trimmed == result ? nil : trimmed
        currentRecord?.editedTranslation = editedResult
        try? currentRecord?.modelContext?.save()
    }

    /// Replaces the result with a refined version (F2) and keeps the engine output as the original.
    func applyRefinement(_ text: String) {
        applyEdit(text)
    }

    func toggleFavorite() {
        setFavorite(!isFavorite)
    }

    func setFavorite(_ favorite: Bool) {
        guard let record = currentRecord else { return }
        record.isFavorite = favorite
        isFavorite = favorite
        try? record.modelContext?.save()
    }

    var hasDownloadableEngines: Bool { !(plan?.downloadable.isEmpty ?? true) }

    // MARK: Language selection

    func setSource(_ language: Language?) {
        if let language, language == target {
            swap()
            return
        }
        source = language
        preferences.source = language
        if let language { preferences.noteRecent(language) }
        languageChanged()
    }

    func setTarget(_ language: Language) {
        // Swapping only makes sense against a source the user picked; in auto detect the target
        // stays exactly as chosen (device bug 2026-12-15: picking Korean left English).
        if !isAutoDetect, language == source {
            swap()
            return
        }
        target = language
        preferences.target = language
        preferences.noteRecent(language)
        languageChanged()
    }

    /// Swaps languages and moves the current result into the input, like every major translator.
    func swap() {
        let newSource = target
        let newTarget = effectiveSource ?? (target == .korean ? .english : .korean)
        let carried = result
        source = newSource
        target = newTarget
        detected = nil
        // Not remembered: next launch starts again on auto detect → the user's own language.
        history?.breakMerge()
        if let carried, !carried.isEmpty {
            inputText = carried
        } else {
            languageChanged()
        }
    }

    // MARK: Input

    func clear() {
        inputText = ""
        history?.breakMerge()
        translateNow()
    }

    func paste(_ text: String) {
        inputText = text
    }

    func load(sourceText: String, source: Language, target: Language) {
        history?.breakMerge()
        self.source = source
        self.target = target
        // Opening a history item shows its pair for now but does not replace the remembered defaults.
        let unchanged = inputText == sourceText
        inputText = sourceText
        if unchanged { translateNow() }
    }

    /// Translates immediately, skipping the debounce (keyboard "done", tests).
    func translateNow() {
        translationTask?.cancel()
        translationTask = Task { await performTranslation() }
    }

    func waitForTranslation() async {
        await translationTask?.value
    }

    func waitForComparison() async {
        await comparisonTask?.value
    }

    // MARK: Comparison

    func toggleComparison() {
        if isComparisonOpen {
            isComparisonOpen = false
            comparisonTask?.cancel()
            return
        }
        isComparisonOpen = true
        runComparison()
    }

    /// Promotes an alternative to the main result and remembers it for this pair.
    func use(_ engine: Engine) {
        guard let pair = currentPair,
              let index = alternatives.firstIndex(where: { $0.engine == engine }),
              case .done(let text) = alternatives[index].state,
              let previousEngine = resultEngine, let previousText = result else { return }
        alternatives[index] = Alternative(engine: previousEngine, state: .done(previousText))
        result = text
        editedResult = nil
        resultEngine = engine
        preferences.setPreferredEngine(engine, for: pair)
        remember(history?.save(source: inputText, translation: text, pair: pair, engine: engine))
    }

    // MARK: Downloads

    func downloadRequiredData() {
        guard case .needsDownload(let engine) = phase, let pair = currentPair,
              let target = registry.engine(engine) else { return }
        phase = .downloading
        translationTask?.cancel()
        translationTask = Task {
            do {
                try await target.prepare(pair)
                onDataChanged?()
                await performTranslation()
            } catch {
                phase = .needsDownload(engine)
            }
        }
    }

    // MARK: Private

    private var currentPair: LanguagePair? {
        guard let source = effectiveSource else { return nil }
        return LanguagePair(source: source, target: target)
    }

    enum Spelling: Equatable {
        /// A sentence with misspelled words: tap to use the fixed text.
        case suggestion(String)
        /// A single misspelled word, translated as `fixed`.
        case corrected(typed: String, fixed: String)
    }

    private(set) var spelling: Spelling?
    /// A word the user chose to translate as typed (not corrected).
    @ObservationIgnored private var keepSpelling: String?

    func applySpellingSuggestion() {
        guard case .suggestion(let fixed) = spelling else { return }
        inputText = fixed
        translateNow()
    }

    func translateAsTyped() {
        guard case .corrected(let typed, _) = spelling else { return }
        keepSpelling = typed
        translateNow()
    }

    /// Auto detect found the input already in the target language: nothing is translated or saved,
    /// and the result area says so (never a silent switch to another target).
    private(set) var alreadyInTarget = false

    private func languageChanged() {
        history?.breakMerge()
        translateNow()
    }

    private func scheduleTranslation() {
        translationTask?.cancel()
        let delay = debounce
        translationTask = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await performTranslation()
        }
    }

    private func performTranslation() async {
        generation += 1
        let current = generation

        var text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            reset()
            return
        }

        if source == nil {
            detected = Self.detectLanguage(text, detector: detector, user: userLanguage) ?? detected ?? fallbackSource()
        }
        guard let pair = currentPair, !pair.isIdentity else {
            alreadyInTarget = currentPair?.isIdentity == true
            result = nil
            phase = .idle
            return
        }
        alreadyInTarget = false

        // Spelling (user report 2026-12-15: "Astonaut" was translated and saved as typed). One
        // misspelled word is translated with the fix, saying so; a sentence gets a suggestion to tap.
        spelling = nil
        if !isLive, let fixed = SpellingCorrector.corrected(text, language: pair.source) {
            if !text.contains(where: { $0.isWhitespace }), keepSpelling != text {
                spelling = .corrected(typed: text, fixed: fixed)
                text = fixed
            } else {
                spelling = .suggestion(fixed)
            }
        }

        // Same text and pair as what is on screen: keep it, and keep an open comparison open.
        let key = "\(pair)|\(text)"
        if key == translatedKey, phase == .done { return }
        comparisonTask?.cancel()

        if result == nil { phase = .translating }
        let statuses = await registry.statuses(for: pair)
        guard current == generation else { return }

        let plan = router.route(pair, statuses: statuses, context: .text,
                                preferred: preferences.preferredEngine(for: pair))
        self.plan = plan

        guard let primary = plan.primary else {
            closeComparison()
            result = nil
            resultEngine = nil
            phase = plan.downloadable.first.map(Phase.needsDownload) ?? .unsupported
            return
        }

        phase = .translating
        do {
            let output = try await registry.translate(text, pair: pair, with: primary)
            guard current == generation, !Task.isCancelled else { return }
            result = output
            editedResult = nil
            resultEngine = primary
            phase = .done
            translatedKey = key
            // Comparison mode stays on while editing: refresh it for the new text.
            if isComparisonOpen, !plan.alternatives.isEmpty {
                runComparison()
            } else {
                closeComparison()
            }
            saveToHistory(source: text, translation: output, pair: pair, engine: primary)
            countForPromo(text)
        } catch {
            guard current == generation, !Task.isCancelled else { return }
            phase = .failed
        }
    }

    /// The text last counted toward the weekly app recommendation (`HomePromo`).
    private var promoCountedText = ""

    /// Counts a new sentence once: translations while it is still being typed ("hel" → "hello") or
    /// heard by voice are the same sentence.
    private func countForPromo(_ text: String) {
        guard !isLive else { return }
        let sameSentence = !promoCountedText.isEmpty
            && (text.hasPrefix(promoCountedText) || promoCountedText.hasPrefix(text))
        promoCountedText = text
        if !sameSentence { HomePromo.recordTranslation() }
    }

    /// True while voice input is filling the input: translations update live but are not saved
    /// until the user stops (device bug 2026-12-15: a half-heard "수 → 수" landed in history).
    var isLive = false

    /// Voice input ended with `text`: translate it if needed and keep it in history once.
    func finishLive(with text: String) {
        isLive = false
        let pending = inputText != text
        inputText = text
        if !pending, phase == .done, let result, let pair = currentPair, let engine = resultEngine,
           translatedKey == "\(pair)|\(text.trimmingCharacters(in: .whitespacesAndNewlines))" {
            saveToHistory(source: text, translation: result, pair: pair, engine: engine)
        } else {
            translateNow()
        }
    }

    private func saveToHistory(source: String, translation: String, pair: LanguagePair, engine: Engine) {
        guard !isLive else { return }
        // Text that came back unchanged (a name, a number, a half-word) is not worth keeping.
        let same = source.trimmingCharacters(in: .whitespacesAndNewlines)
            .caseInsensitiveCompare(translation.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
        guard !same else { return }
        remember(history?.save(source: source, translation: translation, pair: pair, engine: engine))
    }

    private func runComparison() {
        guard let plan, let pair = currentPair else { return }
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        let engines = Array(plan.alternatives.prefix(budget().maxComparisonEngines))
        alternatives = engines.map { Alternative(engine: $0, state: .loading) }
        let current = generation
        comparisonTask?.cancel()
        comparisonTask = Task {
            // One engine at a time keeps only one model in memory (F14).
            for engine in engines {
                guard !Task.isCancelled, current == generation else { return }
                let state: Alternative.State
                do {
                    state = .done(try await registry.translate(text, pair: pair, with: engine))
                } catch {
                    state = .failed
                }
                guard current == generation,
                      let index = alternatives.firstIndex(where: { $0.engine == engine }) else { return }
                alternatives[index].state = state
            }
        }
    }

    private func remember(_ record: TranslationRecord?) {
        currentRecord = record
        isFavorite = record?.isFavorite ?? false
    }

    private func closeComparison() {
        comparisonTask?.cancel()
        isComparisonOpen = false
        alternatives = []
    }

    private func reset() {
        alreadyInTarget = false
        closeComparison()
        translatedKey = nil
        remember(nil)
        result = nil
        editedResult = nil
        resultEngine = nil
        plan = nil
        detected = nil
        phase = .idle
    }

    /// Short input ("hi", "안녕") is too little for statistical detection (device bug 2026-12-15:
    /// it fell back to the last language). The writing decides first; Latin text from a user whose
    /// language is not Latin-script is taken as English.
    static func detectLanguage(_ text: String, detector: LanguageDetector, user: Language) -> Language? {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
        if letters < 12, let byScript = byScript(text, user: user) { return byScript }
        return detector.detect(text) ?? byScript(text, user: user)
    }

    private static func byScript(_ text: String, user: Language) -> Language? {
        var counts: [SpeechLanguageGuess.Script: Int] = [:]
        for scalar in text.unicodeScalars where CharacterSet.letters.contains(scalar) {
            counts[SpeechLanguageGuess.script(ofScalar: scalar), default: 0] += 1
        }
        guard let script = counts.max(by: { $0.value < $1.value })?.key else { return nil }
        switch script {
        case .hangul: return .korean
        case .kana: return Language("ja")
        case .han: return user.code.hasPrefix("zh") ? user : (counts[.kana] != nil ? Language("ja") : Language("zh-Hans"))
        case .thai: return Language("th")
        case .cyrillic: return user.code == "uk" ? user : Language("ru")
        case .arabic: return Language("ar")
        case .devanagari: return Language("hi")
        case .latin: return SpeechLanguageGuess.script(of: user) == .latin ? user : .english
        case .other: return nil
        }
    }

    private func fallbackSource() -> Language {
        target == .korean ? .english : .korean
    }
}
