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

    /// Sentence-based splitting (user decision 2026-12-15): cut at sentence ends, never on a timer.
    @Test func recordingsAreSplitIntoSentences() {
        let words = "오늘 회의를 시작합니다. 첫 번째 안건은 예산입니다 그리고".split(separator: " ").map(String.init)
        // A short pause after a sentence end: cut there, keep the unfinished rest.
        #expect(RecordingSessionModel.sentenceCut(words: words, used: 0, paused: 1.3, span: 8) == 3)
        // No sentence end yet and a short pause: keep waiting (no cut every few seconds).
        #expect(RecordingSessionModel.sentenceCut(words: words, used: 3, paused: 1.3, span: 8) == nil)
        // The speaker stopped (long pause): take everything settled.
        #expect(RecordingSessionModel.sentenceCut(words: words, used: 3, paused: 2.6, span: 8) == words.count)
        // A very long run without any sentence end is cut once at the cap.
        #expect(RecordingSessionModel.sentenceCut(words: words, used: 3, paused: 1.3, span: 30) == words.count)
        // Still talking (no pause): never cut.
        #expect(RecordingSessionModel.sentenceCut(words: words, used: 0, paused: 0.2, span: 40) == nil)
        #expect(RecordingSessionModel.endsSentence("뭐예요?”"))
        #expect(!RecordingSessionModel.endsSentence("그리고"))
    }

    /// Second pass: words with times from the whole file become sentences at their ends.
    @Test func fileTranscriptBecomesTimedSentences() {
        let words: [(text: String, start: TimeInterval)] = [
            ("오늘", 0.0), (" 회의를", 0.4), (" 시작합니다.", 0.9), (" ", 1.5),
            ("첫", 2.0), (" 안건은", 2.3), (" 예산입니다", 2.8),
        ]
        let sentences = FileTranscriber.sentences(from: words)
        #expect(sentences == [
            FileTranscriber.Sentence(start: 0, text: "오늘 회의를 시작합니다."),
            FileTranscriber.Sentence(start: 2.0, text: "첫 안건은 예산입니다"),
        ])
        // No sentence end for a long stretch: cut at the cap, keeping each part's start time.
        let long = (0..<40).map { (text: " 말", start: TimeInterval($0)) }
        let parts = FileTranscriber.sentences(from: long, maxSeconds: 28)
        #expect(parts.count == 2)
        #expect(parts[1].start == 28)
    }

    /// AI fixes are kept only when they stay close to what was heard (or change writing system).
    @Test func implausibleCorrectionsAreDropped() {
        #expect(TranscriptCorrector.isPlausible(original: "하이 하와유", corrected: "Hi, how are you"))
        #expect(TranscriptCorrector.isPlausible(original: "오늘 회의 를 시작 합니다", corrected: "오늘 회의를 시작합니다."))
        #expect(!TranscriptCorrector.isPlausible(original: "예산", corrected: "오늘 회의에서는 예산과 일정, 인력 계획을 모두 논의했습니다."))
        #expect(!TranscriptCorrector.isPlausible(original: "the budget is tight", corrected: "we will hire two people"))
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
