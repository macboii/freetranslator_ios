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
