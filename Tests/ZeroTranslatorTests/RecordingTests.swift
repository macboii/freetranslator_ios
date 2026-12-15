import Testing
import Foundation
import FTCore
@testable import ZeroTranslator

@MainActor
@Suite struct RecordingTests {
    @Test func timestampsFormatMinutesAndHours() {
        #expect(RecordingExport.timestamp(5) == "00:05")
        #expect(RecordingExport.timestamp(125.9) == "02:05")
        #expect(RecordingExport.timestamp(3725) == "1:02:05")
    }

    @Test func segmentsRoundTripThroughStorage() {
        let item = RecordingItem(title: "회의", duration: 60, sourceLanguage: "en", targetLanguage: "ko",
                                 audioFileName: nil, segments: [RecordingSegment(start: 1, original: "Hello", translation: "안녕")])
        var segments = item.segments
        segments[0].bookmarked = true
        item.segments = segments
        #expect(item.segments.first?.bookmarked == true)
        #expect(item.segments.first?.translation == "안녕")
        item.summary = RecordingSummary(summary: "요약", keyPoints: ["a"], actionItems: [])
        #expect(item.summary?.keyPoints == ["a"])
    }

    @Test func markdownHasTranscriptBookmarksAndAttribution() {
        let item = RecordingItem(title: "Lecture", duration: 90, sourceLanguage: "en", targetLanguage: "ko",
                                 audioFileName: nil, segments: [
                                    RecordingSegment(start: 0, original: "Welcome", translation: "환영합니다", engine: "appleStandard"),
                                    RecordingSegment(start: 65, original: "Homework is due Friday", translation: "숙제는 금요일까지",
                                                     engine: "mlKit", bookmarked: true),
                                 ])
        let text = RecordingExport.markdown(for: item)
        #expect(text.contains("# Lecture"))
        #expect(text.contains("**[01:05]** Homework is due Friday"))
        #expect(text.contains("> 숙제는 금요일까지"))
        #expect(text.contains("- [01:05] Homework is due Friday"))
        #expect(text.contains("Google Translate"))
    }

    @Test func pdfHasPagesForLongText() {
        let long = String(repeating: "A long transcript line for paging.\n", count: 400)
        let data = RecordingExport.pdf(from: long)
        #expect(data.count > 1000)
        #expect(String(decoding: data.prefix(5), as: UTF8.self) == "%PDF-")
    }

    @Test func longTranscriptsAreChunked() {
        let text = (0..<500).map { "Sentence number \($0) in a long lecture." }.joined(separator: "\n")
        let chunks = RecordingSummarizer.chunks(of: text, size: 2_000)
        #expect(chunks.count > 1)
        #expect(chunks.allSatisfy { $0.count <= 2_100 })
        #expect(chunks.joined().filter { $0 == "\n" }.count == 500)
    }
}

@MainActor
@Suite struct WordLookupTests {
    private func makeModel(source: Language? = nil, target: Language = .korean)
        throws -> (WordLookupModel, VocabularyStore) {
        let container = try Persistence.makeContainer(inMemory: true)
        let store = VocabularyStore(container: container)
        let registry = EngineRegistry(engines: [
            FakeTranslationEngine(.appleStandard, delay: .milliseconds(1)),
            FakeTranslationEngine(.mlKit, delay: .milliseconds(1)),
        ])
        return (WordLookupModel(registry: registry, vocabulary: store) { (source, target) }, store)
    }

    @Test func showsCandidatesFromEveryEngineAndPreselectsTheFirst() async throws {
        let (model, _) = try makeModel()
        model.term = "perjury"
        model.lookUp()
        await model.waitForLookup()
        #expect(model.phase == .done)
        #expect(model.candidates.map(\.engines) == [[.appleStandard], [.mlKit]])
        #expect(model.meaning == "[STD] ko: perjury")
        #expect(model.pair == LanguagePair(source: .english, target: .korean))
    }

    @Test func choosingAndEditingTheMeaningIsWhatGetsSaved() async throws {
        let (model, store) = try makeModel()
        model.term = "perjury"
        model.lookUp()
        await model.waitForLookup()
        model.choose(model.candidates[1].text)
        model.meaning = "위증(죄)"
        model.meaningChanged()
        model.save()
        #expect(model.isSaved)
        let saved = store.dueItems()
        #expect(saved.map(\.meaning) == ["위증(죄)"])
        #expect(saved.first?.isPhrase == false)
        #expect(!model.canSave)
    }

    @Test func wordInTargetLanguageIsLookedUpTheOtherWay() async throws {
        let (model, _) = try makeModel(target: .korean)
        model.term = "지하철역"
        model.lookUp()
        await model.waitForLookup()
        #expect(model.pair == LanguagePair(source: .korean, target: .english))
    }

    @Test func definitionFormatsLikeADictionary() {
        #expect(WordLookupModel.format(partOfSpeech: "명사", senses: ["위증(죄)", "거짓말"]) == "명사 1. 위증(죄) 2. 거짓말")
    }

    @Test func aiDefinitionHiddenWithoutAppleIntelligence() async throws {
        let (model, _) = try makeModel()
        model.term = "perjury"
        model.lookUp()
        await model.waitForLookup()
        if !FoundationModelsTranslationEngine.isModelAvailable {
            #expect(model.definition == .hidden)
        }
    }
}
