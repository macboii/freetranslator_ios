import Testing
import Foundation
import FTCore
@testable import ZeroTranslator

@MainActor
@Suite struct DictationTests {
    private func makeDictation(granted: Bool = true) -> (Dictation, FakeSpeechRecognizer) {
        let recognizer = FakeSpeechRecognizer()
        recognizer.wordDelay = .milliseconds(5)
        return (Dictation(recognizer: recognizer, silenceTimeout: .milliseconds(80),
                          requestPermission: { granted }), recognizer)
    }

    private func waitUntilIdle(_ dictation: Dictation) async {
        for _ in 0..<200 where dictation.isActive {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func silenceEndsListeningAndDeliversText() async {
        let (dictation, _) = makeDictation()
        var delivered: String?
        dictation.start(language: .korean) { delivered = $0 }
        await waitUntilIdle(dictation)
        #expect(delivered == "역이 어디에 있나요")
        #expect(dictation.state == .idle)
    }

    /// Regression for "tap Voice, start talking, nothing happens": the first words arrive after
    /// several times the silence timeout but within the start window, so listening must not end.
    @Test func firstWordsLaterThanSilenceTimeoutAreNotCutOff() async {
        let recognizer = FakeSpeechRecognizer()
        recognizer.wordDelay = .milliseconds(5)
        recognizer.initialDelay = .milliseconds(300)
        let dictation = Dictation(recognizer: recognizer, silenceTimeout: .milliseconds(80),
                                  startTimeout: .seconds(2), requestPermission: { true })
        var delivered: String?
        dictation.start(language: .korean) { delivered = $0 }
        await waitUntilIdle(dictation)
        #expect(delivered == "역이 어디에 있나요")
        #expect(dictation.failure == nil)
    }

    @Test func hearingNothingTellsTheUser() async {
        let recognizer = FakeSpeechRecognizer()
        recognizer.script = ["ko": ""]
        let dictation = Dictation(recognizer: recognizer, silenceTimeout: .milliseconds(50),
                                  startTimeout: .milliseconds(100), requestPermission: { true })
        var delivered: String?
        dictation.start(language: .korean) { delivered = $0 }
        await waitUntilIdle(dictation)
        #expect(delivered == nil)
        #expect(dictation.failure == .noSpeech)
    }

    /// Manual (translate screen, word lookup): long pauses never end it; only Stop does.
    @Test func manualListeningOutlastsLongPauses() async throws {
        let recognizer = FakeSpeechRecognizer()
        recognizer.wordDelay = .milliseconds(5)
        let dictation = Dictation(recognizer: recognizer, ending: .manual, silenceTimeout: .milliseconds(30),
                                  startTimeout: .seconds(2), requestPermission: { true })
        var delivered: String?
        dictation.start(language: .korean) { delivered = $0 }
        try await Task.sleep(for: .milliseconds(400))   // far past the silence timeout
        #expect(dictation.isActive)
        #expect(dictation.listeningSince != nil)
        #expect(delivered == nil)
        dictation.stop()
        await waitUntilIdle(dictation)
        #expect(delivered == "역이 어디에 있나요")
    }

    /// Manual: saying nothing at all still ends after the start window (30 s in the app), with the notice.
    @Test func manualListeningWithNothingSaidEnds() async {
        let recognizer = FakeSpeechRecognizer()
        recognizer.script = ["ko": ""]
        let dictation = Dictation(recognizer: recognizer, ending: .manual, startTimeout: .milliseconds(100),
                                  requestPermission: { true })
        #expect(Dictation(recognizer: recognizer, ending: .manual).startTimeout == .seconds(30))
        var delivered: String?
        dictation.start(language: .korean) { delivered = $0 }
        await waitUntilIdle(dictation)
        #expect(delivered == nil)
        #expect(dictation.failure == .noSpeech)
    }

    /// Manual: a recognizer that ends on its own mid-session is restarted and the words are appended.
    @Test func manualListeningContinuesAfterTheRecognizerEnds() async throws {
        let recognizer = EndingRecognizer(parts: ["가까운 역", "어디예요"])
        let dictation = Dictation(recognizer: recognizer, ending: .manual, startTimeout: .seconds(2),
                                  requestPermission: { true })
        var delivered: String?
        dictation.start(language: .korean) { delivered = $0 }
        try await Task.sleep(for: .milliseconds(200))
        dictation.stop()
        await waitUntilIdle(dictation)
        #expect(delivered == "가까운 역 어디예요")
    }

    /// The same failure twice in a row is counted, so the alert can lead with "switch method".
    @Test func repeatedFailureIsCounted() async {
        let recognizer = FakeSpeechRecognizer()
        recognizer.script = ["ko": ""]
        let dictation = Dictation(recognizer: recognizer, startTimeout: .milliseconds(50), requestPermission: { true })
        for _ in 0..<2 {
            dictation.start(language: .korean) { _ in }
            await waitUntilIdle(dictation)
        }
        #expect(dictation.failure == .noSpeech)
        #expect(dictation.failureStreak == 2)
        recognizer.script = ["ko": "안녕"]
        recognizer.wordDelay = .milliseconds(1)   // inside the 50 ms start window
        dictation.start(language: .korean) { _ in }
        await waitUntilIdle(dictation)
        #expect(dictation.failureStreak == 0)
    }

    /// Settings > Ready on this iPhone can force the older recognizer.
    @Test func chosenRecognizerIsUsed() async throws {
        let analyzer = FakeSpeechRecognizer()
        analyzer.script = ["ko": "새 인식기"]
        let legacy = FakeSpeechRecognizer()
        legacy.script = ["ko": "기존 인식기"]
        legacy.wordDelay = .milliseconds(1)
        let fallback = FallbackSpeechRecognizer(primary: analyzer, fallback: legacy)
        fallback.choice = .legacy
        let stream = try await fallback.start(language: .korean)
        var last = ""
        for try await text in stream {
            last = text.text
            if last == "기존 인식기" { fallback.stop() }
        }
        #expect(last == "기존 인식기")
    }

    /// Listening in Korean while English is spoken restarts in English and drops the misheard words.
    @Test func switchesToTheLanguageActuallySpoken() async throws {
        let recognizer = FakeSpeechRecognizer()
        recognizer.script = ["ko": "Hows the wister is it funy today", "en": "How is the weather"]
        recognizer.wordDelay = .milliseconds(5)
        let dictation = Dictation(recognizer: recognizer, ending: .manual, startTimeout: .seconds(2),
                                  requestPermission: { true })
        dictation.autoLanguageCandidates = [.korean, .english]
        var delivered: String?
        dictation.start(language: .korean) { delivered = $0 }
        try await Task.sleep(for: .milliseconds(300))
        #expect(dictation.language == .english)
        #expect(dictation.switchedFrom == .korean)
        dictation.stop()
        await waitUntilIdle(dictation)
        #expect(delivered == "How is the weather")
    }

    /// Auto detect listens in two languages at once and follows the one that fits.
    @Test func simultaneousListeningFollowsTheLanguageSpoken() async throws {
        let recognizer = FakeSpeechRecognizer()
        recognizer.script = ["ko": "", "en": "Hi how are you"]
        recognizer.wordDelay = .milliseconds(5)
        let dictation = Dictation(recognizer: recognizer, ending: .manual, startTimeout: .seconds(2),
                                  requestPermission: { true })
        dictation.simultaneousLanguages = [.korean, .english]
        var delivered: String?
        dictation.start(language: .korean) { delivered = $0 }
        try await Task.sleep(for: .milliseconds(200))
        #expect(dictation.language == .english)
        dictation.stop()
        await waitUntilIdle(dictation)
        #expect(delivered == "Hi how are you")
    }

    @Test func permissionDeniedReportsFailure() async {
        let (dictation, _) = makeDictation(granted: false)
        var delivered: String?
        dictation.start(language: .korean) { delivered = $0 }
        await waitUntilIdle(dictation)
        try? await Task.sleep(for: .milliseconds(20))
        #expect(dictation.failure == .permissionDenied)
        #expect(delivered == nil)
    }

    @Test func unsupportedLanguageReportsFailure() async {
        let (dictation, _) = makeDictation()
        dictation.start(language: Language("da")) { _ in }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(dictation.failure == .unsupported)
        #expect(!dictation.isActive)
    }

    @Test func cancelDeliversNothing() async {
        let (dictation, _) = makeDictation()
        var delivered: String?
        dictation.start(language: .korean) { delivered = $0 }
        try? await Task.sleep(for: .milliseconds(20))
        dictation.cancel()
        try? await Task.sleep(for: .milliseconds(150))
        #expect(delivered == nil)
    }
}

@MainActor
@Suite struct ConversationModelTests {
    private func makeModel() throws -> (ConversationModel, UserDefaults) {
        let defaults = try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)"))
        let recognizer = FakeSpeechRecognizer()
        recognizer.wordDelay = .milliseconds(5)
        let dictation = Dictation(recognizer: recognizer, silenceTimeout: .milliseconds(60), requestPermission: { true })
        let registry = EngineRegistry(engines: [FakeTranslationEngine(.appleStandard, delay: .milliseconds(1))])
        let model = ConversationModel(me: .korean, partner: .english, dictation: dictation, registry: registry,
                                      speech: nil, history: nil, defaults: defaults)
        return (model, defaults)
    }

    private func settle(_ model: ConversationModel) async {
        for _ in 0..<200 {
            if !model.dictation.isActive, model.turns.allSatisfy({ $0.translation != nil || $0.failed }) { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func myTurnIsTranslatedForPartner() async throws {
        let (model, _) = try makeModel()
        model.toggleListening(.me)
        await settle(model)
        #expect(model.turns.count == 1)
        #expect(model.latestText(for: .me) == "역이 어디에 있나요")
        #expect(model.latestText(for: .partner) == "[STD] en: 역이 어디에 있나요")
    }

    @Test func partnerTurnIsTranslatedForMe() async throws {
        let (model, _) = try makeModel()
        model.toggleListening(.partner)
        await settle(model)
        #expect(model.latestText(for: .partner) == "It is five minutes away")
        #expect(model.latestText(for: .me) == "[STD] ko: It is five minutes away")
    }

    @Test func typedInputWorksForSidesWithoutSpeech() async throws {
        let (model, _) = try makeModel()
        model.submit("Hello there", from: .partner)
        await settle(model)
        #expect(model.latestText(for: .me) == "[STD] ko: Hello there")
    }

    @Test func layoutDefaultsToFaceToFaceAndIsRemembered() throws {
        let (model, defaults) = try makeModel()
        #expect(model.layout == .faceToFace)
        model.layout = .sideBySide
        let reopened = ConversationModel(me: .korean, partner: .english, dictation: model.dictation,
                                         registry: EngineRegistry(engines: []), speech: nil, history: nil,
                                         defaults: defaults)
        #expect(reopened.layout == .sideBySide)
    }

    @Test func swapExchangesLanguages() throws {
        let (model, _) = try makeModel()
        model.swapLanguages()
        #expect(model.language(of: .me) == .english)
        #expect(model.language(of: .partner) == .korean)
    }

    @Test func partnerPromptUsesPartnerLanguage() {
        #expect(PartnerPrompt.text(for: Language("es")) == "Toca el botón y habla")
        #expect(PartnerPrompt.text(for: Language("da")) == "Tap the button and speak")
        #expect(PartnerPrompt.autonym(Language("es")) == "Español")
    }
}

@MainActor
@Suite struct FallbackRecognizerTests {
    @Test func usesLegacyWhenAnalyzerCannotHandleTheLanguage() async throws {
        let analyzer = FakeSpeechRecognizer()
        analyzer.supported = ["en"]
        analyzer.script = ["en": "analyzer words"]
        let legacy = FakeSpeechRecognizer()
        legacy.script = ["ko": "레거시 인식"]
        legacy.wordDelay = .milliseconds(1)
        let fallback = FallbackSpeechRecognizer(primary: analyzer, fallback: legacy)
        #expect(await fallback.availability(for: .korean) == .ready)
        let stream = try await fallback.start(language: .korean)
        var last = ""
        for try await text in stream {
            last = text.text
            if last == "레거시 인식" { fallback.stop() }
        }
        #expect(last == "레거시 인식")
        #expect(fallback.lastUsed?.contains("FakeSpeechRecognizer") == true)
    }

    /// Device bug 2026-12-15 (iPhone 17): SpeechAnalyzer returned nothing for "안녕". After two silent
    /// sessions in a language, the on-device SFSpeechRecognizer takes over for it.
    @Test func silentNewerRecognizerHandsOverToTheOlderOne() async throws {
        let analyzer = FakeSpeechRecognizer()
        analyzer.script = ["ko": ""]
        let legacy = FakeSpeechRecognizer()
        legacy.script = ["ko": "안녕"]
        legacy.wordDelay = .milliseconds(1)
        let fallback = FallbackSpeechRecognizer(primary: analyzer, fallback: legacy)
        for _ in 0..<2 {
            let stream = try await fallback.start(language: .korean)
            fallback.stop()
            for try await _ in stream {}
        }
        let stream = try await fallback.start(language: .korean)
        var last = ""
        for try await text in stream {
            last = text.text
            fallback.stop()
        }
        #expect(last == "안녕")
    }

    @Test func unsupportedEverywhereIsUnsupported() async {
        let analyzer = FakeSpeechRecognizer()
        analyzer.supported = []
        let legacy = FakeSpeechRecognizer()
        legacy.supported = []
        let fallback = FallbackSpeechRecognizer(primary: analyzer, fallback: legacy)
        #expect(await fallback.availability(for: .korean) == .unsupported)
    }

    /// A long recording keeps going when the recognizer drops mid-sentence: the words heard so far
    /// become a sentence and the next session continues without duplicating them.
    @Test func continuousListeningSurvivesARecognizerDrop() async throws {
        let recognizer = FakeSpeechRecognizer()
        recognizer.wordDelay = .milliseconds(5)
        recognizer.failAfterWords = 2
        let dictation = Dictation(recognizer: recognizer, silenceTimeout: .milliseconds(60),
                                  startTimeout: .milliseconds(500), requestPermission: { true })
        var sentences: [String] = []
        var restarts = 0
        func listen() {
            dictation.start(language: .korean, onEnd: {
                restarts += 1
                if restarts < 2 { listen() }
            }) { sentences.append($0) }
        }
        listen()
        for _ in 0..<200 where restarts < 2 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(sentences == ["역이 어디에", "역이 어디에 있나요"])
    }
}

/// Each session says one part and ends by itself, like the older recognizer timing out.
@MainActor
final class EndingRecognizer: SpeechRecognizing {
    var parts: [String]
    init(parts: [String]) { self.parts = parts }
    func availability(for language: Language) async -> SpeechAvailability { .ready }
    func prepare(_ language: Language) async throws {}
    func start(language: Language) async throws -> AsyncThrowingStream<Transcript, Error> {
        let part = parts.isEmpty ? nil : parts.removeFirst()
        return AsyncThrowingStream { continuation in
            if let part { continuation.yield(Transcript(volatile: part)) }
            if part != nil {
                continuation.finish()
            } else {
                // Out of parts: stay open until stopped.
                Task { try? await Task.sleep(for: .seconds(5)); continuation.finish() }
            }
        }
    }
    func stop() {}
}

/// Device case 2026-12-15: "Hi, how are you" heard by Korean and English transcribers at once.
@Suite struct LanguageChooserTests {
    @Test func englishWinsForEnglishSpeech() {
        let korean = LanguageChooser.score(text: "하이 하와유", confidence: 0.45, language: .korean)
        let english = LanguageChooser.score(text: "Hi, how are you", confidence: 0.9, language: .english)
        #expect(english > korean)
    }

    @Test func koreanWinsForKoreanSpeech() {
        let korean = LanguageChooser.score(text: "안녕하세요 반갑습니다", confidence: 0.9, language: .korean)
        let english = LanguageChooser.score(text: "On your house say oh", confidence: 0.35, language: .english)
        #expect(korean > english)
    }

    @Test func chooserReportsTheBetterTrack() {
        let chooser = LanguageChooser(languages: [.korean, .english])
        _ = chooser.update(0, text: "하이 하와유", isFinal: true, confidence: 0.4)
        let best = chooser.update(1, text: "Hi, how are you", isFinal: true, confidence: 0.92)
        #expect(best?.language == .english)
        #expect(best?.finalized == "Hi, how are you")
    }

    @Test func mixedSpeechKeepsEachPhraseInItsOwnLanguage() {
        let chooser = LanguageChooser(languages: [.korean, .english])
        // 0–2 s Korean, 2–4 s English: each transcriber wrote both stretches in its own language.
        _ = chooser.update(0, text: "오늘 회의를 시작하겠습니다", isFinal: true, confidence: 0.9, start: 0, end: 2)
        _ = chooser.update(1, text: "Oh no he we see a cat", isFinal: true, confidence: 0.3, start: 0, end: 2)
        _ = chooser.update(0, text: "렛츠 톡 어바웃 더 버짓", isFinal: true, confidence: 0.35, start: 2.1, end: 4)
        let best = chooser.update(1, text: "Let's talk about the budget", isFinal: true, confidence: 0.92, start: 2.1, end: 4)
        #expect(best?.finalized == "오늘 회의를 시작하겠습니다 Let's talk about the budget")
        #expect(best?.language == .english)
    }

    @Test func phrasesWaitUntilEveryTranscriberSettledThem() {
        let chooser = LanguageChooser(languages: [.korean, .english])
        let early = chooser.update(0, text: "오늘 회의를 시작하겠습니다", isFinal: true, confidence: 0.9, start: 0, end: 2)
        #expect(early?.finalized == "")
        #expect(early?.volatile == "오늘 회의를 시작하겠습니다")
        // The other transcriber heard nothing there and moved on: the phrase is not held back forever.
        let later = chooser.update(1, text: "Next item", isFinal: true, confidence: 0.9, start: 6, end: 7)
        #expect(later?.finalized == "오늘 회의를 시작하겠습니다")
        #expect(chooser.flush().finalized == "오늘 회의를 시작하겠습니다 Next item")
    }
}

