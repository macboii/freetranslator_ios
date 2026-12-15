import SwiftUI
#if !targetEnvironment(simulator)
import MLKitTranslate
#endif

// S2 spike: does ML Kit Translate build and run with Xcode 27 / Swift 6? Measures model size and latency.

@main
struct MLKitSpikeApp: App {
    var body: some Scene { WindowGroup { SpikeView() } }
}

struct SpikeView: View {
    @State private var log = "ready"

    var body: some View {
        NavigationStack {
            List {
                Button("ko→da 모델 받기 (Wi-Fi)") { Task { log = await Spike.download() } }
                Button("ko→da 번역 ×5 (비행기 모드 가능)") { Task { log = await Spike.translate() } }
                Button("받은 모델 목록") { log = Spike.listModels() }
                Text(log).font(.caption.monospaced()).textSelection(.enabled)
            }
            .navigationTitle("ML Kit S2")
        }
    }
}

#if !targetEnvironment(simulator)
@MainActor
enum Spike {
    static let options = TranslatorOptions(sourceLanguage: .korean, targetLanguage: .danish)

    static func download() async -> String {
        let translator = Translator.translator(options: options)
        let conditions = ModelDownloadConditions(allowsCellularAccess: false, allowsBackgroundDownloading: true)
        let start = Date()
        return await withCheckedContinuation { continuation in
            translator.downloadModelIfNeeded(with: conditions) { error in
                let seconds = Date().timeIntervalSince(start)
                continuation.resume(returning: error.map { "download error: \($0)" }
                                    ?? String(format: "downloaded in %.1fs\n%@", seconds, listModels()))
            }
        }
    }

    static func translate() async -> String {
        let translator = Translator.translator(options: options)
        var lines: [String] = []
        for text in ["가까운 지하철역이 어디인가요?", "감사합니다", "영수증 좀 주시겠어요?", "덜 맵게 해 주실 수 있나요?", "길을 잃었어요"] {
            let start = Date()
            let output: String = await withCheckedContinuation { continuation in
                translator.translate(text) { result, error in
                    continuation.resume(returning: result ?? "ERROR \(String(describing: error))")
                }
            }
            lines.append(String(format: "%.0fms  %@ → %@", Date().timeIntervalSince(start) * 1000, text, output))
        }
        return lines.joined(separator: "\n")
    }

    static func listModels() -> String {
        let models = ModelManager.modelManager().downloadedTranslateModels
        return "models: " + models.map(\.language.rawValue).sorted().joined(separator: ", ")
    }
}
#else
@MainActor
enum Spike {
    static func download() async -> String { "simulator: ML Kit not linked" }
    static func translate() async -> String { "simulator: ML Kit not linked" }
    static func listModels() -> String { "simulator" }
}
#endif
