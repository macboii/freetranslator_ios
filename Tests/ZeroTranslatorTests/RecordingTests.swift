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

    /// Several language versions of one recording (user request 2026-12-15).
    @Test func addingALanguageKeepsTheFirstAndEditsRetranslateAll() async throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let store = RecordingStore(container: container)
        let item = RecordingItem(title: "회의", duration: 6, sourceLanguage: "en", targetLanguage: "ko",
                                 audioFileName: nil,
                                 segments: [RecordingSegment(start: 0, original: "One"), RecordingSegment(start: 3, original: "Two")])
        store.save(item)
        let registry = EngineRegistry(engines: [FakeTranslationEngine(.appleStandard, delay: .milliseconds(1))])
        await RecordingTranslator.translateRemaining(item, registry: registry, context: store.context)
        item.extraLanguages.append("ja")
        await RecordingTranslator.translateRemaining(item, language: "ja", registry: registry, context: store.context)
        #expect(item.translationLanguages == ["ko", "ja"])
        #expect(item.segments[0].translation(in: "ko", primary: "ko")?.hasSuffix("ko: One") == true)
        #expect(item.segments[0].translation(in: "ja", primary: "ko")?.hasSuffix("ja: One") == true)
        // Editing a sentence clears every version; translating again fills them all.
        var segments = item.segments
        segments[1].original = "Two!"
        segments[1].clearTranslations()
        item.segments = segments
        await RecordingTranslator.translateRemaining(item, registry: registry, context: store.context)
        #expect(item.segments[1].translation(in: "ko", primary: "ko")?.hasSuffix("ko: Two!") == true)
        #expect(item.segments[1].translation(in: "ja", primary: "ko")?.hasSuffix("ja: Two!") == true)
    }

    /// Recordings saved before language versions existed still open.
    @Test func olderSegmentsDecode() throws {
        let json = #"[{"id":"7F0E5C7A-6B3B-4F59-9F1B-0D2C3A4B5C6D","start":1.5,"original":"Hi","translation":"안녕","bookmarked":false}]"#
        let segments = try JSONDecoder().decode([RecordingSegment].self, from: Data(json.utf8))
        #expect(segments.first?.translation(in: "ko", primary: "ko") == "안녕")
        #expect(segments.first?.translations == nil)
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
        #expect(sentences.map { FileTranscriber.Sentence(start: $0.start, text: $0.text) } == [
            FileTranscriber.Sentence(start: 0, text: "오늘 회의를 시작합니다."),
            FileTranscriber.Sentence(start: 2.0, text: "첫 안건은 예산입니다"),
        ])
        // No sentence end for a long stretch: cut at the cap, keeping each part's start time.
        let long = (0..<40).map { (text: " 말", start: TimeInterval($0)) }
        let parts = FileTranscriber.sentences(from: long, maxSeconds: 28)
        #expect(parts.count == 2)
        #expect(parts[1].start == 28)
    }

    /// Device recording 2026-12-15 (15 s Korean, then English), as transcribed on the Mac by each
    /// language: each stretch keeps the language that fits it.
    @Test func mixedLanguageRecordingKeepsTheFittingLanguagePerStretch() {
        func phrase(_ start: Double, _ end: Double, _ confidence: Double, _ text: String, _ language: Language) -> FileTranscriber.Phrase {
            FileTranscriber.Phrase(start: start, end: end, confidence: confidence, words: [(text, start)], language: language)
        }
        let korean: [FileTranscriber.Phrase] = [
            phrase(8.8, 22.0, 0.83, "목욕하려고 옷 벗어야 돼. 무슨 뜻인지는 이 사람을 보면 바로 알 수 있습니다.", .korean),
            phrase(22.9, 30.0, 0.66, "play had and 10mites 1nd 107cens coter.", .korean),
        ]
        let english: [FileTranscriber.Phrase] = [
            phrase(3.7, 21.0, 0.25, "You go with bug time. Oh, my touch was one of those. 10, 20.", .english),
            phrase(22.3, 26.5, 0.36, "Get to play ahead... in 15 minutes.", .english),
        ]
        let merged = FileTranscriber.merge(korean + english)
        #expect(merged.map(\.language) == [.korean, .english])
        #expect(merged.last?.text == "Get to play ahead... in 15 minutes.")
        let sentences = FileTranscriber.sentences(from: merged)
        #expect(sentences.first?.language == .korean)
        #expect(sentences.last?.language == .english)
    }

    /// AI fixes are kept only when they stay close to what was heard (or change writing system).
    @Test func implausibleCorrectionsAreDropped() {
        #expect(TranscriptCorrector.isPlausible(original: "하이 하와유", corrected: "Hi, how are you"))
        #expect(TranscriptCorrector.isPlausible(original: "오늘 회의 를 시작 합니다", corrected: "오늘 회의를 시작합니다."))
        #expect(!TranscriptCorrector.isPlausible(original: "예산", corrected: "오늘 회의에서는 예산과 일정, 인력 계획을 모두 논의했습니다."))
        #expect(!TranscriptCorrector.isPlausible(original: "the budget is tight", corrected: "we will hire two people"))
    }

    /// AI-reviewed translations keep the writing system and roughly the length of the machine one.
    @Test func implausibleTranslationReviewsAreDropped() {
        #expect(TranslationReviewer.isPlausible(translation: "회의 시작합니다", revised: "회의를 시작하겠습니다."))
        #expect(!TranslationReviewer.isPlausible(translation: "회의를 시작합니다", revised: "We start the meeting."))
        #expect(!TranslationReviewer.isPlausible(translation: "예산", revised: "예산과 일정, 인력 계획을 모두 논의했습니다."))
        #expect(!TranslationReviewer.isPlausible(translation: "예산", revised: ""))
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
@Suite struct SpellingTests {
    /// User report 2026-12-15: "Astonaut" was looked up, translated and saved as typed.
    @Test func misspelledWordsAreFixed() {
        #expect(SpellingCorrector.corrected("Astonaut", language: .english) == "Astronaut")
        #expect(SpellingCorrector.corrected("Astronaut", language: .english) == nil)
        // In a sentence only the misspelled word changes (the dictionary picks the replacement).
        let fixed = SpellingCorrector.corrected("Where is the libary", language: .english)
        #expect(fixed?.hasPrefix("Where is the ") == true)
        #expect(fixed?.hasSuffix("libary") == false)
    }

    @Test func partsOfSpeechAreShownInTheAppLanguage() {
        #expect(WordLookupModel.localizedPartOfSpeech("Noun") == String(localized: "pos.noun"))
        #expect(WordLookupModel.localizedPartOfSpeech("명사") == "명사")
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

@Suite struct LiveCaptionTypingTests {
    @Test func typesTowardTheTargetAndCatchesUp() {
        #expect(LiveCaptionTyping.next(shown: "", target: "안녕") == "안")
        let far = LiveCaptionTyping.next(shown: "", target: String(repeating: "a", count: 80))
        #expect(far.count == 10)
        #expect(LiveCaptionTyping.next(shown: "done", target: "done") == "done")
    }

    @Test func revisionKeepsOnlyWhatStillMatches() {
        #expect(LiveCaptionTyping.commonPrefix("Hows it", "How's it going") == "How")
        #expect(LiveCaptionTyping.commonPrefix("", "abc") == "")
    }
}
