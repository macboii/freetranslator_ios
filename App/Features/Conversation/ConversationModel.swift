import Foundation
import FTCore

/// Two people taking turns speaking; each turn is translated for the other side (F4).
@MainActor
@Observable
final class ConversationModel {
    enum Side: Hashable { case me, partner }

    enum Layout: String { case faceToFace, sideBySide }

    struct Turn: Identifiable, Equatable {
        let id = UUID()
        let side: Side
        let original: String
        var translation: String?
        var engine: Engine?
        var failed = false
    }

    private(set) var myLanguage: Language
    private(set) var partnerLanguage: Language
    private(set) var turns: [Turn] = []
    private(set) var activeSide: Side?
    private(set) var speechSupport: [Side: SpeechAvailability] = [:]

    var layout: Layout {
        didSet { defaults.set(layout.rawValue, forKey: Self.layoutKey) }
    }
    var autoSpeak: Bool {
        didSet { defaults.set(autoSpeak, forKey: Self.autoSpeakKey) }
    }

    let dictation: Dictation
    private let registry: EngineRegistry
    private let router: EngineRouter
    private let speech: SpeechSynthesizer?
    private let history: HistoryStore?
    private let defaults: UserDefaults

    private static let layoutKey = "conversation.layout"
    private static let autoSpeakKey = "conversation.autoSpeak"

    init(me: Language, partner: Language, dictation: Dictation, registry: EngineRegistry,
         router: EngineRouter = EngineRouter(), speech: SpeechSynthesizer?, history: HistoryStore?,
         defaults: UserDefaults = .standard) {
        self.myLanguage = me
        self.partnerLanguage = partner
        self.dictation = dictation
        self.registry = registry
        self.router = router
        self.speech = speech
        self.history = history
        self.defaults = defaults
        self.layout = defaults.string(forKey: Self.layoutKey).flatMap(Layout.init) ?? .faceToFace
        self.autoSpeak = defaults.object(forKey: Self.autoSpeakKey) as? Bool ?? true
    }

    func language(of side: Side) -> Language {
        side == .me ? myLanguage : partnerLanguage
    }

    /// Whether this side can speak; unsupported sides type instead.
    func canSpeak(_ side: Side) -> Bool {
        speechSupport[side] != .unsupported
    }

    func loadSpeechSupport() async {
        speechSupport[.me] = await dictation.availability(for: myLanguage)
        speechSupport[.partner] = await dictation.availability(for: partnerLanguage)
    }

    /// The newest line in this side's language: what they said, or the translation of what they heard.
    func latestText(for side: Side) -> String? {
        guard let turn = turns.last else { return nil }
        return turn.side == side ? turn.original : turn.translation
    }

    /// The live transcript while this side is speaking.
    /// True when the line shown on this side is an ML Kit translation (needs Google attribution).
    func showsGoogleAttribution(for side: Side) -> Bool {
        guard let turn = turns.last, turn.side != side else { return false }
        return turn.engine == .mlKit
    }

    func liveText(for side: Side) -> String? {
        guard activeSide == side, dictation.isActive else { return nil }
        return dictation.text
    }

    func toggleListening(_ side: Side) {
        if activeSide == side, dictation.isActive {
            dictation.stop()
            return
        }
        speech?.stop()
        activeSide = side
        dictation.start(language: language(of: side)) { [weak self] text in
            self?.submit(text, from: side)
        }
    }

    /// Typed input for a side whose language has no on-device recognition.
    func submit(_ text: String, from side: Side) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        activeSide = nil
        turns.append(Turn(side: side, original: trimmed))
        let index = turns.count - 1
        Task { await translate(turnAt: index) }
    }

    func swapLanguages() {
        dictation.cancel()
        activeSide = nil
        (myLanguage, partnerLanguage) = (partnerLanguage, myLanguage)
        Task { await loadSpeechSupport() }
    }

    func end(saving: Bool) {
        dictation.cancel()
        speech?.stop()
        activeSide = nil
        guard saving else { return }
        for turn in turns {
            guard let translation = turn.translation else { continue }
            let pair = LanguagePair(source: language(of: turn.side), target: language(of: other(turn.side)))
            history?.breakMerge()
            history?.save(source: turn.original, translation: translation, pair: pair,
                          engine: turn.engine ?? .appleStandard, inputMode: "conversation")
        }
    }

    var hasContent: Bool { turns.contains { $0.translation != nil } }

    private func other(_ side: Side) -> Side { side == .me ? .partner : .me }

    /// Engine per language pair, chosen once: checking every engine's status on every turn was
    /// part of the delay before the spoken translation.
    @ObservationIgnored private var engines: [LanguagePair: Engine] = [:]

    private func translate(turnAt index: Int) async {
        let turn = turns[index]
        let pair = LanguagePair(source: language(of: turn.side), target: language(of: other(turn.side)))
        if engines[pair] == nil {
            engines[pair] = router.route(pair, statuses: await registry.statuses(for: pair), context: .conversation).primary
        }
        guard let engine = engines[pair] else {
            turns[index].failed = true
            return
        }
        do {
            let output = try await registry.translate(turn.original, pair: pair, with: engine)
            guard index < turns.count, turns[index].id == turn.id else { return }
            turns[index].translation = output
            turns[index].engine = engine
            if autoSpeak {
                speech?.speak(output, language: pair.target)
            }
        } catch {
            turns[index].failed = true
        }
    }
}

/// "Tap the button and speak" in the partner's own language, so a stranger can use it unprompted.
enum PartnerPrompt {
    static func text(for language: Language) -> String {
        prompts[language.code] ?? prompts["en"] ?? ""
    }

    private static let prompts: [String: String] = [
        "ko": "버튼을 누르고 말하세요",
        "en": "Tap the button and speak",
        "ja": "ボタンを押して話してください",
        "zh-Hans": "请按下按钮后说话",
        "zh-Hant": "請按下按鈕後說話",
        "es": "Toca el botón y habla",
        "fr": "Appuyez sur le bouton et parlez",
        "de": "Tippen Sie auf die Taste und sprechen Sie",
        "it": "Tocca il pulsante e parla",
        "pt": "Toque no botão e fale",
        "ru": "Нажмите кнопку и говорите",
        "ar": "اضغط على الزر وتحدث",
        "hi": "बटन दबाएँ और बोलें",
        "id": "Ketuk tombol lalu bicara",
        "th": "แตะปุ่มแล้วพูด",
        "vi": "Nhấn nút và nói",
        "tr": "Düğmeye dokunun ve konuşun",
        "pl": "Dotknij przycisku i mów",
        "nl": "Tik op de knop en spreek",
        "uk": "Натисніть кнопку й говоріть",
    ]

    /// The language's name written in that language (e.g. "Español"), for the partner's mic button.
    static func autonym(_ language: Language) -> String {
        let name = Locale(identifier: language.code).localizedString(forIdentifier: language.code) ?? language.code
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}
