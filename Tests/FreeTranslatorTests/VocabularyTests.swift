import Testing
import Foundation
import SwiftData
import FTCore
@testable import FreeTranslator

@MainActor
@Suite struct VocabularyStoreTests {
    let pair = LanguagePair(source: .korean, target: .english)

    private func makeStore() throws -> (VocabularyStore, ModelContainer) {
        let container = try Persistence.makeContainer(inMemory: true)
        return (VocabularyStore(context: container.mainContext), container)
    }

    @Test func savingSameTermTwiceKeepsOne() throws {
        let (store, container) = try makeStore()
        store.save(term: "역", meaning: "station", pair: pair)
        store.save(term: "역 ", meaning: "Station", pair: pair)
        let items = try container.mainContext.fetch(FetchDescriptor<VocabItem>())
        #expect(items.count == 1)
        #expect(items.first?.meaning == "Station")
        #expect(store.contains(term: "역", pair: pair))
    }

    @Test func sentencesBecomePhrases() throws {
        let (store, _) = try makeStore()
        #expect(store.save(term: "가까운 지하철역이 어디인가요?", meaning: "Where is the station?", pair: pair).isPhrase)
        #expect(!store.save(term: "역", meaning: "station", pair: pair).isPhrase)
    }

    @Test func newItemsAreDueAndReviewSchedulesThem() throws {
        let (store, _) = try makeStore()
        let item = store.save(term: "역", meaning: "station", pair: pair)
        #expect(store.dueItems().count == 1)
        store.record(item, knewIt: true)
        #expect(item.box == 2)
        #expect(store.dueItems().isEmpty)
        store.record(item, knewIt: false, now: .now.addingTimeInterval(86_400 * 10))
        #expect(item.box == 1)
    }

    @Test func foldersFilterDueItems() throws {
        let (store, _) = try makeStore()
        let trip = store.makeFolder(named: "일본 여행")
        store.save(term: "역", meaning: "station", pair: pair, folder: trip)
        store.save(term: "물", meaning: "water", pair: pair)
        #expect(store.dueItems(folder: trip).map(\.term) == ["역"])
        #expect(store.dueItems().count == 2)
    }
}

@MainActor
@Suite struct ResultEditTests {
    @Test func editReplacesShownResultAndIsKeptInHistory() async throws {
        let preferences = Preferences(defaults: try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)")))
        preferences.source = .korean
        preferences.target = .english
        let container = try Persistence.makeContainer(inMemory: true)
        let history = HistoryStore(context: container.mainContext)
        let model = TranslateModel(registry: EngineRegistry(engines: [FakeTranslationEngine(.appleStandard, delay: .milliseconds(1))]),
                                   preferences: preferences, history: history, debounce: .milliseconds(1))
        model.inputText = "안녕하세요"
        model.translateNow()
        await model.waitForTranslation()
        model.applyEdit("Hello there")
        #expect(model.shownResult == "Hello there")
        #expect(model.result == "[STD] en: 안녕하세요")
        let record = try #require(history.recent(limit: 1).first)
        #expect(record.editedTranslation == "Hello there")
        #expect(record.translatedText == "[STD] en: 안녕하세요")
        model.applyEdit("")
        #expect(model.shownResult == model.result)
        #expect(record.editedTranslation == nil)
    }
}
