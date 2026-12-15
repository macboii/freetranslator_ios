import Testing
import Foundation
import SwiftData
import FTCore
@testable import FreeTranslator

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
        history = HistoryStore(context: container.mainContext)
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
        return (HistoryStore(context: container.mainContext, limit: limit), container)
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
        let store = HistoryStore(context: container.mainContext, isEnabled: { false })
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
        #expect(Preferences.defaultTarget(deviceLanguage: "ko") == .english)
        #expect(Preferences.defaultTarget(deviceLanguage: "ja") == .korean)
        #expect(Preferences.defaultTarget(deviceLanguage: nil) == .korean)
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
        let history = HistoryStore(context: container.mainContext)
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
