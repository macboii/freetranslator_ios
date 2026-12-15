import Testing
import Foundation
import SwiftData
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

    /// A recording left "in progress" by a crash keeps its saved sentences and is closed on next launch.
    @Test func interruptedRecordingIsRecoveredOnLaunch() async throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let store = RecordingStore(container: container)
        let item = RecordingItem(title: "회의", duration: 42, sourceLanguage: "en", targetLanguage: "ko",
                                 audioFileName: nil, segments: [RecordingSegment(start: 3, original: "Hello")])
        item.inProgress = true
        store.save(item)
        await store.recoverInterrupted()
        #expect(item.inProgress == false)
        #expect(item.segments.map(\.original) == ["Hello"])
        #expect(item.duration == 42)
    }

    @Test func sentencesLeftUntranslatedAreFinishedAfterSaving() async throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let store = RecordingStore(container: container)
        let item = RecordingItem(title: "회의", duration: 9, sourceLanguage: "en", targetLanguage: "ko",
                                 audioFileName: nil,
                                 segments: [RecordingSegment(start: 0, original: "One", translation: "하나"),
                                            RecordingSegment(start: 3, original: "Two"),
                                            RecordingSegment(start: 6, original: "Three")])
        store.save(item)
        let registry = EngineRegistry(engines: [FakeTranslationEngine(.appleStandard, delay: .milliseconds(1))])
        await RecordingTranslator.translateRemaining(item, registry: registry, context: store.context)
        let translations = item.segments.map(\.translation)
        #expect(translations[0] == "하나")
        #expect(translations[1]?.hasSuffix("ko: Two") == true)
        #expect(translations[2]?.hasSuffix("ko: Three") == true)
    }

    @Test func storageCheckReportsRoom() {
        // The simulator always has room; this guards against the check throwing or crashing.
        #expect(RecordingStore.hasRoomForLongRecording)
    }

    /// Sentences are cut from settled words only, by word, so a recognizer revising earlier words
    /// ("Hows the wither" → "How's the weather") never cuts a word or repeats one.
    @Test func sentencesComeFromSettledWords() {
        // Settled words grew after a pause: they become the sentence.
        #expect(RecordingSessionModel.sentenceSource(finalized: "How's the weather", whole: "How's the weather is it",
                                                     usedWords: 0, paused: 1.5) == "How's the weather")
        // Only volatile words so far, newer recognizer: wait instead of cutting.
        #expect(RecordingSessionModel.sentenceSource(finalized: "How's the weather", whole: "How's the weather is it sunny",
                                                     usedWords: 3, paused: 1.5) == nil)
        // Older recognizer (nothing settles until the end): a longer pause cuts the whole text.
        #expect(RecordingSessionModel.sentenceSource(finalized: "", whole: "Hows the wither",
                                                     usedWords: 0, paused: 2.5) == "Hows the wither")
        // A revision of already-used words keeps the word count, so the next sentence starts cleanly.
        #expect(RecordingSessionModel.words("How's the weather is it sunny", after: 3) == "is it sunny")
    }

    @Test func titlesLeftMidCompositionFallBackToTheDefault() {
        #expect(RecordingSessionView.usableTitle("ㄴ") == nil)
        #expect(RecordingSessionView.usableTitle("  ") == nil)
        #expect(RecordingSessionView.usableTitle(" 주간 회의 ") == "주간 회의")
    }

    /// Spoken language → translation: the user's own language, or its partner when that is spoken.
    @Test func detectedSpeechTranslatesIntoTheUsersLanguage() {
        #expect(RecordingSessionModel.translationTarget(for: .english, user: .korean) == .korean)
        #expect(RecordingSessionModel.translationTarget(for: .korean, user: .korean) == .english)
    }

    /// A Korean recognizer hearing English writes Latin letters: switch to English. Korean text
    /// from a Korean recognizer stays.
    @Test func wrongLanguageIsNoticedFromTheWriting() {
        let candidates: [Language] = [.korean, .english, Language("ja")]
        #expect(SpeechLanguageGuess.better(than: .korean, transcript: "Hows the wister is it funy", candidates: candidates) == .english)
        #expect(SpeechLanguageGuess.better(than: .korean, transcript: "오늘 날씨가 어때요 맑아요", candidates: candidates) == nil)
        #expect(SpeechLanguageGuess.better(than: .english, transcript: "오늘 날씨가 어때요 맑아요", candidates: candidates) == .korean)
    }

    /// Pauses in a recording do not make the app give up on the newer recognizer.
    @Test func recordingSilenceDoesNotDemoteTheRecognizer() async throws {
        let analyzer = FakeSpeechRecognizer()
        analyzer.script = ["ko": ""]
        let legacy = FakeSpeechRecognizer()
        legacy.script = ["ko": "기존"]
        let fallback = FallbackSpeechRecognizer(primary: analyzer, fallback: legacy)
        fallback.countsSilence = false
        for _ in 0..<3 {
            let stream = try await fallback.start(language: .korean)
            fallback.stop()
            for try await _ in stream {}
        }
        #expect(fallback.lastUsed?.contains("FakeSpeechRecognizer") == true)
        analyzer.script = ["ko": "새"]
        analyzer.wordDelay = .milliseconds(1)
        let stream = try await fallback.start(language: .korean)
        var last = ""
        for try await text in stream {
            last = text.text
            fallback.stop()
        }
        #expect(last == "새")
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
        let model = WordLookupModel(registry: registry, vocabulary: store) { (source, target) }
        model.userLanguage = .korean
        return (model, store)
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

    /// Device bug 2026-12-15: auto detect + target English + "Perjury" showed "Perjury" (en→en or ko→en).
    @Test func meaningIsInTheUsersLanguageNotTheTranslateTarget() throws {
        let (model, _) = try makeModel(source: nil, target: .english)
        #expect(model.resolvePair(for: "Perjury") == LanguagePair(source: .english, target: .korean))
        #expect(model.resolvePair(for: "위증") == LanguagePair(source: .korean, target: .english))
        // Document or camera context with a known source: still explained in the user's language.
        let (document, _) = try makeModel(source: Language("de"), target: .english)
        #expect(document.resolvePair(for: "Meineid") == LanguagePair(source: Language("de"), target: .korean))
    }

    @Test func meaningLanguageChosenOnTheLookupWins() throws {
        let (model, _) = try makeModel(source: nil, target: .english)
        model.meaningOverride = Language("ja")
        #expect(model.resolvePair(for: "Perjury").target == Language("ja"))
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

@MainActor
@Suite struct SourceWordsTests {
    @Test func splitsSpacedAndUnspacedLanguagesIntoDistinctWords() {
        #expect(SourceWordsStrip.words(in: "The station, the STATION!", language: .english) == ["The", "station"])
        let japanese = SourceWordsStrip.words(in: "駅はどこですか", language: Language("ja"))
        #expect(japanese.contains("駅"))
        #expect(SourceWordsStrip.words(in: "123 , .", language: .english).isEmpty)
    }

    @Test func lookupsAreRememberedOnceAndMoveToTop() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let store = VocabularyStore(container: container)
        let pair = LanguagePair(source: .english, target: .korean)
        store.recordLookup(term: "station", meaning: "역", pair: pair)
        store.recordLookup(term: "train", meaning: "기차", pair: pair)
        store.recordLookup(term: "station", meaning: "정거장", pair: pair)
        let records = try container.mainContext.fetch(
            FetchDescriptor<LookupRecord>(sortBy: [SortDescriptor(\.lookedUpAt, order: .reverse)]))
        #expect(records.map(\.term) == ["station", "train"])
        #expect(records.first?.meaning == "정거장")
    }
}
