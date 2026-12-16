import AVFoundation
import os
import UIKit
import FTCore

/// Example content for App Store screenshots (`-demo -demo-lang <code>`): what someone who speaks that
/// language would have after a trip and a lecture. Only the inputs are written here; every translation
/// is made by the real engines when the content is seeded.
@MainActor
enum DemoContent {
    /// The UI language being shot (one of the 12 UI languages).
    static var language: Language {
        Language(UserDefaults.standard.string(forKey: "demo-lang") ?? Locale.preferredLanguages.first ?? "en")
    }

    /// The language the user translates into: English, or Japanese for English speakers.
    static var target: Language { language == .english ? Language("ja") : .english }

    static func seed(_ environment: AppEnvironment) async {
        let native = language, foreign = target
        let lines = phrases[native.code] ?? phrases["en"]!
        // The home screen first: it is the first screenshot, and nothing below may hold it up. Translating
        // it once here downloads the ML Kit model when Apple's languages are not on the device.
        _ = await translate(lines.home, LanguagePair(source: native, target: foreign), environment, timeout: 120)
        environment.translate.inputText = lines.home
        environment.translate.translateNow()

        // History: travel phrases translated earlier, oldest first so the newest is on top.
        for (index, text) in lines.history.enumerated() {
            let pair = LanguagePair(source: native, target: foreign)
            if let (output, engine) = await translate(text, pair, environment) {
                environment.history.save(source: text, translation: output, pair: pair, engine: engine,
                                         now: .now.addingTimeInterval(Double(index - 10) * 3600))
            }
        }

        // Vocabulary: words met abroad and in the lecture, with their meanings.
        for term in foreign == .english ? englishWords : japaneseWords {
            let pair = LanguagePair(source: foreign, target: native)
            if let (meaning, _) = await translate(term, pair, environment) {
                environment.vocabulary.save(term: term, meaning: meaning, pair: pair)
            }
        }

        // A finished recording; its translation is filled in by the real engines when it is opened.
        var start: TimeInterval = 2
        let segments = (foreign == .english ? englishLecture : japaneseMeeting).map { text in
            defer { start += Double(text.count) / 11 + 1.5 }
            return RecordingSegment(start: start, original: text)
        }
        let id = UUID()
        let item = RecordingItem(id: id, title: lines.recordingTitle, duration: start + 4, sourceLanguage: foreign.code,
                                 targetLanguage: native.code, audioFileName: silentAudio(id: id, seconds: start + 4),
                                 segments: segments)
        item.transcriptPass = 2
        environment.recordings.save(item)
        let registry = environment.registry, context = environment.recordings.context
        _ = await withTimeout(60) {
            await RecordingTranslator.translateRemaining(item, registry: registry, context: context)
        }
    }

    /// A seed step that hangs (a model download that never starts) is left behind instead of stalling the rest.
    /// Not a task group: leaving one waits for every child, including the one that hangs.
    private static func withTimeout<T: Sendable>(_ seconds: Double, _ work: @escaping @MainActor () async -> T) async -> T? {
        await withCheckedContinuation { (continuation: CheckedContinuation<T?, Never>) in
            let once = Once()
            Task { @MainActor in
                let value = await work()
                if once.claim() { continuation.resume(returning: value) }
            }
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                if once.claim() { continuation.resume(returning: nil) }
            }
        }
    }

    private final class Once: Sendable {
        private let taken = OSAllocatedUnfairLock(initialState: false)
        func claim() -> Bool { taken.withLock { taken in defer { taken = true }; return !taken } }
    }

    /// A silent audio file of the recording's length, so its screen shows the player as after a real one.
    private static func silentAudio(id: UUID, seconds: Double) -> String? {
        guard let url = try? RecordingStore.newAudioURL(id: id),
              let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1),
              let file = try? AVAudioFile(forWriting: url, settings: format.settings),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(seconds * 16_000))
        else { return nil }
        buffer.frameLength = buffer.frameCapacity
        try? file.write(from: buffer)
        return url.lastPathComponent
    }

    /// The word tapped for the dictionary screenshot.
    static var lookupWord: String { target == .english ? "design" : "デザイン" }

    /// Installed engines first; ML Kit downloads its model without any UI when needed.
    /// The first translation of a language may download its ML Kit model (about 30 MB), so it waits longer.
    private static func translate(_ text: String, _ pair: LanguagePair, _ environment: AppEnvironment,
                                  timeout: Double = 25) async -> (String, Engine)? {
        await withTimeout(timeout) { await translateNow(text, pair, environment) } ?? nil
    }

    private static func translateNow(_ text: String, _ pair: LanguagePair,
                                     _ environment: AppEnvironment) async -> (String, Engine)? {
        let plan = EngineRouter().route(pair, statuses: await environment.registry.statuses(for: pair), context: .text)
        if let engine = plan.primary, let output = try? await environment.registry.translate(text, pair: pair, with: engine) {
            return (output, engine)
        }
        guard plan.downloadable.contains(.mlKit), let mlKit = environment.registry.engine(.mlKit) else { return nil }
        try? await mlKit.prepare(pair)
        guard let output = try? await environment.registry.translate(text, pair: pair, with: .mlKit) else { return nil }
        return (output, .mlKit)
    }

    /// A café menu in the language being translated from, as a photo of a printed card.
    static func menuImage() -> UIImage {
        let japanese = target != .english
        let lines: [(String, Bool)] = japanese
            ? [("カフェ ルナ", true), ("朝食", true), ("アボカドトースト　1,200円", false), ("ブルーベリーパンケーキ　1,100円", false),
               ("ランチ", true), ("グリルチキンサラダ　1,400円", false), ("トマトスープとパン　900円", false),
               ("ドリンク", true), ("オレンジジュース　500円", false), ("アイスバニララテ　600円", false)]
            : [("Café Luna", true), ("Breakfast", true), ("Avocado toast with poached egg   $12", false),
               ("Blueberry pancakes with maple syrup   $11", false), ("Lunch", true),
               ("Grilled chicken salad   $14", false), ("Tomato soup with sourdough bread   $9", false),
               ("Drinks", true), ("Fresh orange juice   $5", false), ("Iced vanilla latte   $6", false)]
        let size = CGSize(width: 1170, height: 1900)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor(red: 0.96, green: 0.93, blue: 0.86, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.45, green: 0.33, blue: 0.22, alpha: 1).setStroke()
            let border = UIBezierPath(rect: CGRect(x: 50, y: 50, width: size.width - 100, height: size.height - 100))
            border.lineWidth = 6
            border.stroke()
            var y: CGFloat = 130
            for (index, (text, heading)) in lines.enumerated() {
                let isTitle = index == 0
                let font = isTitle ? UIFont(name: japanese ? "HiraMinProN-W6" : "Georgia-Bold", size: 92)
                    : UIFont(name: japanese ? (heading ? "HiraMinProN-W6" : "HiraMinProN-W3") : (heading ? "Georgia-Bold" : "Georgia"),
                             size: heading ? 62 : 46)
                let style = NSMutableParagraphStyle()
                style.alignment = isTitle || heading ? .center : .left
                let ink = heading ? UIColor(red: 0.45, green: 0.25, blue: 0.12, alpha: 1) : UIColor(white: 0.15, alpha: 1)
                let string = NSAttributedString(string: text, attributes: [
                    .font: font ?? .systemFont(ofSize: 46), .foregroundColor: ink, .paragraphStyle: style])
                if heading && !isTitle { y += 40 }
                string.draw(in: CGRect(x: 120, y: y, width: size.width - 240, height: 140))
                // Items far enough apart that each is read as its own line, not one paragraph.
                y += isTitle ? 170 : (heading ? 150 : 120)
            }
        }
    }

    struct Phrases {
        let home: String
        let history: [String]
        let recordingTitle: String
    }

    static let phrases: [String: Phrases] = [
        "ko": Phrases(home: "이 근처에 늦게까지 여는 약국이 있나요?",
                      history: ["공항까지 가는 표 두 장 주세요.", "카드로 결제할 수 있나요?", "7시에 두 명 예약했어요."],
                      recordingTitle: "디자인 씽킹 특강"),
        "en": Phrases(home: "Is there a pharmacy near here that's open late?",
                      history: ["Two tickets to the airport, please.", "Can I pay by card?", "I booked a table for two at seven."],
                      recordingTitle: "Tokyo team meeting"),
        "ja": Phrases(home: "この近くに遅くまで開いている薬局はありますか？",
                      history: ["空港までの切符を2枚ください。", "カードで払えますか？", "7時に2名で予約しています。"],
                      recordingTitle: "デザイン思考の講義"),
        "zh-Hans": Phrases(home: "这附近有营业到很晚的药店吗？",
                           history: ["请给我两张去机场的票。", "可以刷卡吗？", "我预订了七点两个人的位子。"],
                           recordingTitle: "设计思维讲座"),
        "zh-Hant": Phrases(home: "這附近有營業到很晚的藥局嗎？",
                           history: ["請給我兩張到機場的票。", "可以刷卡嗎？", "我訂了七點兩個人的位子。"],
                           recordingTitle: "設計思維講座"),
        "pt-BR": Phrases(home: "Tem alguma farmácia aqui perto que fica aberta até tarde?",
                         history: ["Duas passagens para o aeroporto, por favor.", "Posso pagar com cartão?",
                                   "Reservei uma mesa para dois às sete."],
                         recordingTitle: "Aula de Design Thinking"),
        "es": Phrases(home: "¿Hay alguna farmacia cerca de aquí que abra hasta tarde?",
                      history: ["Dos billetes para el aeropuerto, por favor.", "¿Puedo pagar con tarjeta?",
                                "Reservé una mesa para dos a las siete."],
                      recordingTitle: "Clase de Design Thinking"),
        "de": Phrases(home: "Gibt es hier in der Nähe eine Apotheke, die lange geöffnet hat?",
                      history: ["Zwei Fahrkarten zum Flughafen, bitte.", "Kann ich mit Karte bezahlen?",
                                "Ich habe einen Tisch für zwei um sieben Uhr reserviert."],
                      recordingTitle: "Vorlesung Design Thinking"),
        "fr": Phrases(home: "Y a-t-il une pharmacie ouverte tard près d'ici ?",
                      history: ["Deux billets pour l'aéroport, s'il vous plaît.", "Je peux payer par carte ?",
                                "J'ai réservé une table pour deux à 19 heures."],
                      recordingTitle: "Cours de design thinking"),
        "vi": Phrases(home: "Gần đây có nhà thuốc nào mở cửa đến khuya không?",
                      history: ["Cho tôi hai vé đi sân bay.", "Tôi có thể trả bằng thẻ không?",
                                "Tôi đã đặt bàn cho hai người lúc 7 giờ."],
                      recordingTitle: "Bài giảng Tư duy thiết kế"),
        "th": Phrases(home: "แถวนี้มีร้านขายยาที่เปิดดึกไหมคะ",
                      history: ["ขอตั๋วไปสนามบินสองใบค่ะ", "จ่ายด้วยบัตรได้ไหมคะ", "จองโต๊ะสำหรับสองคนไว้ตอนหนึ่งทุ่มค่ะ"],
                      recordingTitle: "บรรยาย Design Thinking"),
        "id": Phrases(home: "Apakah ada apotek di dekat sini yang buka sampai malam?",
                      history: ["Dua tiket ke bandara, ya.", "Bisa bayar pakai kartu?",
                                "Saya sudah pesan meja untuk dua orang jam tujuh."],
                      recordingTitle: "Kuliah Design Thinking"),
    ]

    static let englishLecture = [
        "Good morning, everyone. Today we're going to talk about design thinking.",
        "It starts with empathy: understanding the people you are designing for.",
        "Before you build anything, go out and watch how people actually work.",
        "Then define the problem in one clear sentence.",
        "Next week, each team will present three ideas and a quick prototype.",
        "Any questions before we start?",
    ]

    static let japaneseMeeting = [
        "おはようございます。では、今週の進捗から始めましょう。",
        "新しいアプリのデザインは金曜日までに完成する予定です。",
        "ユーザーテストは来週の火曜日に行います。",
        "予算については、もう少し検討が必要です。",
        "次回の会議は木曜日の午後三時からです。",
    ]

    /// Concrete words: a single word without context translates reliably only when it has one meaning.
    static let englishWords = ["breakfast", "airport", "pharmacy", "passport", "allergy"]
    static let japaneseWords = ["朝食", "空港", "薬局", "パスポート", "アレルギー"]
}
