import SwiftUI
import Translation
import FoundationModels
import Speech
import AVFoundation
import VisionKit

// Phase 0 spike (S1, S3, S5, S6 lists). Throwaway code: measures and exports CSV, nothing else.

@main
struct EngineLabApp: App {
    var body: some Scene {
        WindowGroup { LabView() }
    }
}

struct LabView: View {
    @State private var log = ""
    @State private var csv = ""
    @State private var running = false
    @State private var downloadConfig: TranslationSession.Configuration?
    @State private var downloadTarget = "en"

    var body: some View {
        NavigationStack {
            List {
                Section("0. 준비 (Wi-Fi에서 한 번)") {
                    Picker("받을 언어 (한국어와 쌍)", selection: $downloadTarget) {
                        ForEach(["en", "ja", "zh-Hans", "es", "fr", "vi", "th"], id: \.self) { Text($0) }
                    }
                    Button("한국어 ↔ \(downloadTarget) 언어 받기") {
                        downloadConfig = .init(source: .init(identifier: "ko"), target: .init(identifier: downloadTarget))
                    }
                }
                Section("1. 측정 (비행기 모드 권장)") {
                    Button("S1 · Apple 번역 지원표 + 기기 상태") { run { await Lab.s1Availability() } }
                    Button("S1 · 속도 (일반 vs 고품질, 5문장 × 3회)") { run { await Lab.s1Speed() } }
                    Button("S3 · 60문장 비교 (일반 / 고품질 / Foundation Models)") { run { await Lab.s3Compare() } }
                    Button("S5/S6 · 음성·읽기·카메라 지원 언어") { run { await Lab.s5Lists() } }
                }
                Section("결과") {
                    if running { ProgressView() }
                    if !csv.isEmpty {
                        ShareLink(item: csv, preview: SharePreview("EngineLab.csv")) {
                            Label("CSV 내보내기", systemImage: "square.and.arrow.up")
                        }
                    }
                    Text(log).font(.caption.monospaced()).textSelection(.enabled)
                }
            }
            .navigationTitle("EngineLab")
            .translationTask(downloadConfig) { @concurrent session in
                do {
                    try await session.prepareTranslation()
                    await MainActor.run { log = "받기 완료\n" + log }
                } catch {
                    await MainActor.run { log = "받기 실패: \(error)\n" + log }
                }
            }
        }
    }

    private func run(_ work: @escaping @MainActor () async -> (log: String, csv: String)) {
        running = true
        Task {
            let output = await work()
            log = output.log
            csv = output.csv
            running = false
        }
    }
}

enum Lab {
    static let appleLanguages = ["ko", "en", "ja", "zh-Hans", "zh-Hant", "es", "fr", "de", "it", "pt",
                                 "ru", "ar", "hi", "id", "th", "vi", "tr", "pl", "nl", "uk"]

    static func deviceLine() -> String {
        let fm: String = switch SystemLanguageModel.default.availability {
        case .available: "available"
        case .unavailable(let reason): "unavailable(\(reason))"
        }
        var info = utsname()
        uname(&info)
        let model = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return "device=\(model) os=\(ProcessInfo.processInfo.operatingSystemVersionString) foundationModels=\(fm) date=\(Date.now.formatted(.iso8601))"
    }

    // MARK: S1

    @concurrent
    static func status(_ source: String, _ target: String) async -> String {
        let status = await LanguageAvailability().status(from: .init(identifier: source), to: .init(identifier: target))
        switch status {
        case .installed: return "installed"
        case .supported: return "supported"
        case .unsupported: return "unsupported"
        @unknown default: return "unknown"
        }
    }

    static func s1Availability() async -> (log: String, csv: String) {
        var rows = ["source,target,status"]
        for anchor in ["ko", "en"] {
            for other in appleLanguages where other != anchor {
                rows.append("\(anchor),\(other),\(await status(anchor, other))")
                rows.append("\(other),\(anchor),\(await status(other, anchor))")
            }
        }
        let csv = "# \(deviceLine())\n" + rows.joined(separator: "\n")
        return (csv, csv)
    }

    /// Translates on a fresh session; returns text or "ERROR: …" and milliseconds.
    @concurrent
    static func translate(_ text: String, from: String, to: String, highFidelity: Bool) async -> (String, Int) {
        let clock = ContinuousClock()
        let start = clock.now
        do {
            let session: TranslationSession
            if #available(iOS 26.4, *) {
                session = TranslationSession(installedSource: .init(identifier: from), target: .init(identifier: to),
                                             preferredStrategy: highFidelity ? .highFidelity : .lowLatency)
            } else {
                session = TranslationSession(installedSource: .init(identifier: from), target: .init(identifier: to))
            }
            let response = try await session.translate(text)
            return (response.targetText, ms(clock.now - start))
        } catch {
            return ("ERROR: \(error)", ms(clock.now - start))
        }
    }

    @concurrent
    static func foundationTranslate(_ text: String, from: String, to: String) async -> (String, Int) {
        let clock = ContinuousClock()
        let start = clock.now
        guard SystemLanguageModel.default.availability == .available else { return ("ERROR: FM unavailable", 0) }
        let names = Locale(identifier: "en")
        let source = names.localizedString(forIdentifier: from) ?? from
        let target = names.localizedString(forIdentifier: to) ?? to
        let session = LanguageModelSession(instructions: """
            You are a professional translator. Translate the user's text from \(source) to \(target). \
            Keep the tone and politeness level. Output only the translation, nothing else.
            """)
        do {
            let response = try await session.respond(to: text)
            return (response.content.trimmingCharacters(in: .whitespacesAndNewlines), ms(clock.now - start))
        } catch {
            return ("ERROR: \(error)", ms(clock.now - start))
        }
    }

    static func ms(_ duration: Duration) -> Int {
        Int(duration.components.seconds * 1000 + duration.components.attoseconds / 1_000_000_000_000_000)
    }

    static func s1Speed() async -> (log: String, csv: String) {
        let samples = Array(Sentences.all.prefix(5))
        var rows = ["round,id,strategy,ms,output"]
        for round in 1...3 {
            for sample in samples {
                for hf in [false, true] {
                    let (out, ms) = await translate(sample.text, from: sample.from, to: sample.to, highFidelity: hf)
                    rows.append("\(round),\(sample.id),\(hf ? "highFidelity" : "lowLatency"),\(ms),\(csvEscape(out))")
                }
            }
        }
        let csv = "# \(deviceLine())\n" + rows.joined(separator: "\n")
        return (csv, csv)
    }

    // MARK: S3

    static func s3Compare() async -> (log: String, csv: String) {
        var rows = ["id,from,to,source,lowLatency,ms,highFidelity,ms,foundationModels,ms"]
        for sample in Sentences.all {
            let (low, lowMs) = await translate(sample.text, from: sample.from, to: sample.to, highFidelity: false)
            let (high, highMs) = await translate(sample.text, from: sample.from, to: sample.to, highFidelity: true)
            let (fm, fmMs) = await foundationTranslate(sample.text, from: sample.from, to: sample.to)
            rows.append([String(sample.id), sample.from, sample.to, csvEscape(sample.text),
                         csvEscape(low), String(lowMs), csvEscape(high), String(highMs),
                         csvEscape(fm), String(fmMs)].joined(separator: ","))
        }
        let csv = "# \(deviceLine())\n" + rows.joined(separator: "\n")
        return ("완료: \(Sentences.all.count)문장 × 3엔진. CSV를 내보내세요.\n\n" + csv, csv)
    }

    // MARK: S5 / S6

    static func s5Lists() async -> (log: String, csv: String) {
        var lines = ["# \(deviceLine())"]
        let transcriber = await SpeechTranscriber.supportedLocales.map(\.identifier).sorted()
        let installed = await SpeechTranscriber.installedLocales.map(\.identifier).sorted()
        lines.append("speechTranscriber.supported,\(transcriber.joined(separator: " "))")
        lines.append("speechTranscriber.installed,\(installed.joined(separator: " "))")
        let legacy = SFSpeechRecognizer.supportedLocales().map(\.identifier).sorted().filter {
            SFSpeechRecognizer(locale: Locale(identifier: $0))?.supportsOnDeviceRecognition == true
        }
        lines.append("sfSpeech.onDevice,\(legacy.joined(separator: " "))")
        let voices = Set(AVSpeechSynthesisVoice.speechVoices().map(\.language)).sorted()
        lines.append("tts.voices,\(voices.joined(separator: " "))")
        let ocr = await MainActor.run { DataScannerViewController.supportedTextRecognitionLanguages.sorted() }
        lines.append("dataScanner.ocr,\(ocr.joined(separator: " "))")
        lines.append("dataScanner.isSupported,\(await MainActor.run { DataScannerViewController.isSupported })")
        let csv = lines.joined(separator: "\n")
        return (csv, csv)
    }

    static func csvEscape(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\"", with: "\"\"").replacingOccurrences(of: "\n", with: " ") + "\""
    }
}
