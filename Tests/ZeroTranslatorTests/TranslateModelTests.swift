import Testing
import Foundation
import SwiftData
import FTCore
@testable import ZeroTranslator

@MainActor
private struct Harness {
    let model: TranslateModel
    let preferences: Preferences
    let history: HistoryStore
    let engines: [Engine: FakeTranslationEngine]

    init(engines kinds: [Engine] = [.appleHighFidelity, .appleStandard, .mlKit],
         status: @escaping (LanguagePair) -> PairStatus = { _ in .ready }) throws {
        let suite = "test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        preferences = Preferences(defaults: defaults)
        preferences.source = .korean
        preferences.target = .english
        let container = try Persistence.makeContainer(inMemory: true)
        history = HistoryStore(container: container)
        var map: [Engine: FakeTranslationEngine] = [:]
        for kind in kinds {
            map[kind] = FakeTranslationEngine(kind, delay: .milliseconds(1), status: status)
        }
        engines = map
        model = TranslateModel(registry: EngineRegistry(engines: kinds.compactMap { map[$0] }),
                               preferences: preferences, history: history, debounce: .milliseconds(1))
        // The container must outlive the model context used by HistoryStore.
        Self.containers.append(container)
    }

    static var containers: [ModelContainer] = []

    func type(_ text: String) async {
        model.inputText = text
        model.translateNow()
        await model.waitForTranslation()
    }
}

@MainActor
@Suite struct TranslateModelTests {
    @Test func translatesWithFirstEngineAndSavesHistory() async throws {
        let h = try Harness()
        await h.type("안녕하세요")
        #expect(h.model.phase == .done)
        #expect(h.model.resultEngine == .appleHighFidelity)
        #expect(h.model.result == "[HQ] en: 안녕하세요")
        #expect(h.history.recent(limit: 10).count == 1)
    }

    /// Device bug 2026-12-15: voice input's half-heard words were saved ("수 → 수"). While live,
    /// translations update but history waits for Stop, then keeps one record.
    @Test func liveVoiceInputIsSavedOnceWhenStopped() async throws {
        let h = try Harness()
        h.model.isLive = true
        await h.type("수")
        await h.type("수요일에 만나요")
        #expect(h.model.result == "[HQ] en: 수요일에 만나요")
        #expect(h.history.recent(limit: 10).isEmpty)
        h.model.finishLive(with: "수요일에 만나요")
        await h.model.waitForTranslation()
        #expect(h.history.recent(limit: 10).map(\.sourceText) == ["수요일에 만나요"])
    }

    @Test func emptyInputResetsToIdle() async throws {
        let h = try Harness()
        await h.type("안녕")
        await h.type("   ")
        #expect(h.model.phase == .idle)
        #expect(h.model.result == nil)
    }

    @Test func comparisonFillsAlternativesInOrder() async throws {
        let h = try Harness()
        await h.type("안녕하세요")
        #expect(h.model.compareCount == 2)
        h.model.toggleComparison()
        await h.model.waitForComparison()
        #expect(h.model.alternatives.map(\.engine) == [.appleStandard, .mlKit])
        #expect(h.model.alternatives.allSatisfy { if case .done = $0.state { true } else { false } })
    }

    @Test func comparisonRunsEnginesOnlyWhenAsked() async throws {
        let h = try Harness()
        await h.type("안녕하세요")
        #expect(h.engines[.mlKit]?.translateCount == 0)
        h.model.toggleComparison()
        await h.model.waitForComparison()
        #expect(h.engines[.mlKit]?.translateCount == 1)
    }

    @Test func usingAlternativePromotesItAndRemembersPreference() async throws {
        let h = try Harness()
        await h.type("안녕하세요")
        h.model.toggleComparison()
        await h.model.waitForComparison()
        h.model.use(.mlKit)
        #expect(h.model.resultEngine == .mlKit)
        #expect(h.model.alternatives.contains { $0.engine == .appleHighFidelity })
        #expect(h.preferences.preferredEngine(for: LanguagePair(source: .korean, target: .english)) == .mlKit)

        await h.type("감사합니다")
        #expect(h.model.resultEngine == .mlKit)
    }

    @Test func swapCarriesResultIntoInput() async throws {
        let h = try Harness()
        await h.type("안녕하세요")
        let result = try #require(h.model.result)
        h.model.swap()
        #expect(h.model.inputText == result)
        #expect(h.model.effectiveSource == .english)
        #expect(h.model.target == .korean)
    }

    @Test func choosingTargetEqualToSourceSwaps() async throws {
        let h = try Harness()
        h.model.setTarget(.korean)
        #expect(h.model.effectiveSource == .english)
        #expect(h.model.target == .korean)
    }

    @Test func autoDetectFindsJapanese() async throws {
        let h = try Harness()
        h.model.setSource(nil)
        await h.type("すみません、この近くにコンビニはありますか。")
        #expect(h.model.detected == Language("ja"))
        #expect(h.model.result?.hasPrefix("[HQ] en:") == true)
    }

    @Test func needsDownloadWhenNoEngineReady() async throws {
        let h = try Harness(status: { _ in .needsDownload })
        await h.type("안녕하세요")
        #expect(h.model.phase == .needsDownload(.appleHighFidelity))
        h.model.downloadRequiredData()
        await h.model.waitForTranslation()
        #expect(h.model.phase == .done)
    }

    @Test func unsupportedPairShowsUnsupported() async throws {
        let h = try Harness(status: { _ in .unsupported })
        await h.type("안녕하세요")
        #expect(h.model.phase == .unsupported)
    }

    @Test func engineFailureShowsFailedState() async throws {
        let h = try Harness(engines: [.appleStandard])
        h.engines[.appleStandard]?.failure = TranslationEngineError.emptyResult
        await h.type("안녕하세요")
        #expect(h.model.phase == .failed)
    }

    @Test func choicePersistsAcrossLaunches() async throws {
        let h = try Harness()
        h.model.setTarget(Language("ja"))
        let reopened = TranslateModel(registry: EngineRegistry(engines: []), preferences: h.preferences,
                                      history: nil)
        #expect(reopened.target == Language("ja"))
        #expect(reopened.effectiveSource == .korean)
    }
}

@MainActor
@Suite struct HistoryStoreTests {
    let pair = LanguagePair(source: .korean, target: .english)

    private func makeStore(limit: Int = 1000) throws -> (HistoryStore, ModelContainer) {
        let container = try Persistence.makeContainer(inMemory: true)
        return (HistoryStore(container: container, limit: limit), container)
    }

    @Test func typingTheSameSentenceKeepsOneRecord() throws {
        let (store, container) = try makeStore()
        let start = Date()
        store.save(source: "안녕", translation: "Hi", pair: pair, engine: .appleStandard, now: start)
        store.save(source: "안녕하세요", translation: "Hello", pair: pair, engine: .appleStandard,
                   now: start.addingTimeInterval(2))
        let records = store.recent(limit: 10)
        #expect(records.count == 1)
        #expect(records.first?.sourceText == "안녕하세요")
        _ = container
    }

    @Test func differentSentenceCreatesNewRecord() throws {
        let (store, container) = try makeStore()
        store.save(source: "안녕하세요", translation: "Hello", pair: pair, engine: .appleStandard)
        store.save(source: "감사합니다", translation: "Thanks", pair: pair, engine: .appleStandard)
        #expect(store.recent(limit: 10).count == 2)
        _ = container
    }

    @Test func oldEditsDoNotMerge() throws {
        let (store, container) = try makeStore()
        let start = Date()
        store.save(source: "안녕", translation: "Hi", pair: pair, engine: .appleStandard, now: start)
        store.save(source: "안녕하세요", translation: "Hello", pair: pair, engine: .appleStandard,
                   now: start.addingTimeInterval(120))
        #expect(store.recent(limit: 10).count == 2)
        _ = container
    }

    /// Device bug 2026-12-15: "Perjury → 거짓" saved twice. The same text and pair moves to the top instead.
    @Test func sameTextLaterMovesExistingRecordToTop() throws {
        let (store, container) = try makeStore()
        let start = Date()
        let first = try #require(store.save(source: "Perjury", translation: "거짓", pair: pair, engine: .appleStandard, now: start))
        store.breakMerge()
        store.save(source: "Station", translation: "역", pair: pair, engine: .appleStandard, now: start.addingTimeInterval(5))
        store.breakMerge()
        let again = store.save(source: "Perjury", translation: "위증", pair: pair, engine: .appleStandard,
                               now: start.addingTimeInterval(300))
        let records = store.recent(limit: 10)
        #expect(records.count == 2)
        #expect(again === first)
        #expect(records.first?.sourceText == "Perjury")
        #expect(records.first?.translatedText == "위증")
        _ = container
    }

    @Test func limitDropsOldestNonFavorites() throws {
        let (store, container) = try makeStore(limit: 2)
        let first = try #require(store.save(source: "하나", translation: "One", pair: pair, engine: .appleStandard))
        first.isFavorite = true
        store.breakMerge()
        store.save(source: "둘", translation: "Two", pair: pair, engine: .appleStandard)
        store.breakMerge()
        store.save(source: "셋", translation: "Three", pair: pair, engine: .appleStandard)
        let texts = Set(store.recent(limit: 10).map(\.sourceText))
        #expect(texts == ["하나", "셋"])
        _ = container
    }

    @Test func disabledHistorySavesNothing() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let store = HistoryStore(container: container, isEnabled: { false })
        store.save(source: "안녕", translation: "Hi", pair: pair, engine: .appleStandard)
        #expect(store.recent(limit: 10).isEmpty)
    }
}

@Suite struct LanguageDetectorTests {
    let detector = LanguageDetector(candidates: LanguageCatalog.planned.languages)

    @Test(arguments: [
        ("가까운 지하철역이 어디인가요?", "ko"),
        ("Where is the nearest subway station?", "en"),
        ("すみません、この近くにコンビニはありますか。", "ja"),
        ("¿Dónde está la estación de metro más cercana?", "es"),
    ])
    func detects(_ text: String, _ code: String) {
        #expect(detector.detect(text) == Language(code))
    }

    @Test func tooShortReturnsNil() {
        #expect(detector.detect("a") == nil)
    }
}

@MainActor
@Suite struct PreferencesTests {
    @Test func defaultTargetFollowsDeviceLanguage() {
        // User decision 2026-12-15: translate into the user's own language by default.
        #expect(Preferences.defaultTarget(uiLanguage: "ko") == .korean)
        #expect(Preferences.defaultTarget(uiLanguage: "ja") == Language("ja"))
        #expect(Preferences.defaultTarget(uiLanguage: "zh-Hant") == Language("zh-Hant"))
        #expect(Preferences.defaultTarget(uiLanguage: "pt-BR") == Language("pt"))
        #expect(Preferences.defaultTarget(uiLanguage: nil) == .english)
        #expect(Preferences.partner(of: .korean) == .english)
        #expect(Preferences.partner(of: Language("ja")) == .korean)
    }

    @Test func appearanceDefaultsToDark() throws {
        let defaults = try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)"))
        #expect(Preferences(defaults: defaults).appearance == .dark)
    }

    @Test func recentLanguagesKeepFiveMostRecent() throws {
        let defaults = try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)"))
        let preferences = Preferences(defaults: defaults)
        for code in ["en", "ja", "fr", "de", "es", "it", "ja"] {
            preferences.noteRecent(Language(code))
        }
        #expect(preferences.recentLanguages.map(\.code) == ["ja", "it", "es", "de", "fr"])
    }
}

@MainActor
@Suite struct FavoriteTests {
    @Test func favoriteMarksCurrentHistoryRecord() async throws {
        let suite = "test-\(UUID().uuidString)"
        let preferences = Preferences(defaults: try #require(UserDefaults(suiteName: suite)))
        preferences.source = .korean
        preferences.target = .english
        let container = try Persistence.makeContainer(inMemory: true)
        let history = HistoryStore(container: container)
        let model = TranslateModel(registry: EngineRegistry(engines: [FakeTranslationEngine(.appleStandard, delay: .milliseconds(1))]),
                                   preferences: preferences, history: history, debounce: .milliseconds(1))
        #expect(!model.canFavorite)
        model.inputText = "안녕하세요"
        model.translateNow()
        await model.waitForTranslation()
        #expect(model.canFavorite)
        model.toggleFavorite()
        #expect(model.isFavorite)
        #expect(history.recent(limit: 1).first?.isFavorite == true)
        model.clear()
        model.translateNow()
        await model.waitForTranslation()
        #expect(!model.canFavorite)
    }
}

@MainActor
@Suite struct ShortInputDetectionTests {
    let detector = LanguageDetector(candidates: LanguageCatalog.planned.languages)

    /// One or two words are decided by their writing (device bug 2026-12-15: "hi" was not detected).
    @Test func shortInputIsDetectedByItsWriting() {
        #expect(TranslateModel.detectLanguage("hi", detector: detector, user: .korean) == .english)
        #expect(TranslateModel.detectLanguage("안녕", detector: detector, user: .korean) == .korean)
        #expect(TranslateModel.detectLanguage("ありがとう", detector: detector, user: .korean) == Language("ja"))
        #expect(TranslateModel.detectLanguage("Hi, how are you", detector: detector, user: .korean) == .english)
    }
}

@MainActor
@Suite struct OwnLanguageDirectionTests {
    /// Auto detect + Korean input + target Korean: the target stays Korean, nothing is translated
    /// or saved, and the result area says why; English input then goes en → ko (device bug 2026-12-15).
    @Test func inputAlreadyInTheTargetIsExplainedNotSwitched() async throws {
        let preferences = Preferences(defaults: try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)")))
        preferences.target = .english
        let model = TranslateModel(registry: EngineRegistry(engines: [FakeTranslationEngine(.appleStandard, delay: .milliseconds(1))]),
                                   preferences: preferences, history: nil, debounce: .milliseconds(1))
        model.inputText = "안녕하세요 반갑습니다"
        model.translateNow()
        await model.waitForTranslation()
        model.setTarget(.korean)
        await model.waitForTranslation()
        #expect(model.target == .korean)
        #expect(model.result == nil)
        #expect(model.alreadyInTarget)
        model.inputText = "Where is the station"
        model.translateNow()
        await model.waitForTranslation()
        #expect(!model.alreadyInTarget)
        #expect(model.result?.hasPrefix("[STD] ko:") == true)
    }

    /// Older installs stored the default target without a "chosen" mark; it no longer sticks.
    @Test func onlyAChosenTargetIsRemembered() throws {
        let defaults = try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)"))
        defaults.set("en", forKey: "pair.target")
        let preferences = Preferences(defaults: defaults)
        #expect(preferences.target == nil)
        preferences.target = .english
        #expect(preferences.target == .english)
    }
}

@MainActor
@Suite struct ComparisonStabilityTests {
    private func makeModel() throws -> (TranslateModel, FakeTranslationEngine) {
        let preferences = Preferences(defaults: try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)")))
        preferences.source = .korean
        preferences.target = .english
        let mlKit = FakeTranslationEngine(.mlKit, delay: .milliseconds(1))
        let registry = EngineRegistry(engines: [FakeTranslationEngine(.appleStandard, delay: .milliseconds(1)), mlKit])
        return (TranslateModel(registry: registry, preferences: preferences, history: nil,
                               debounce: .milliseconds(1)), mlKit)
    }

    @Test func retranslatingSameTextKeepsComparisonOpen() async throws {
        let (model, _) = try makeModel()
        model.inputText = "안녕하세요"
        model.translateNow()
        await model.waitForTranslation()
        model.toggleComparison()
        await model.waitForComparison()
        model.translateNow()
        await model.waitForTranslation()
        #expect(model.isComparisonOpen)
        #expect(model.alternatives.count == 1)
    }

    @Test func editingWhileComparingRefreshesAlternatives() async throws {
        let (model, mlKit) = try makeModel()
        model.inputText = "안녕"
        model.translateNow()
        await model.waitForTranslation()
        model.toggleComparison()
        await model.waitForComparison()
        model.inputText = "안녕하세요"
        model.translateNow()
        await model.waitForTranslation()
        await model.waitForComparison()
        #expect(model.isComparisonOpen)
        #expect(mlKit.translateCount == 2)
        #expect(model.alternatives.first?.state == .done("[MLK] en: 안녕하세요"))
    }

    @Test func clearingClosesComparisonAtOnce() async throws {
        let (model, _) = try makeModel()
        model.inputText = "안녕하세요"
        model.translateNow()
        await model.waitForTranslation()
        model.toggleComparison()
        model.clear()
        await model.waitForTranslation()
        #expect(!model.isComparisonOpen)
        #expect(model.result == nil)
    }
}

@MainActor
@Suite struct InputLimitTests {
    @Test func inputIsCappedAtFiveThousandCharacters() throws {
        let preferences = Preferences(defaults: try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)")))
        let model = TranslateModel(registry: EngineRegistry(engines: []), preferences: preferences, history: nil)
        model.inputText = String(repeating: "가", count: 6000)
        #expect(model.inputText.count == TranslateModel.maxInputLength)
    }
}
