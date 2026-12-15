import Foundation
import FTCore

/// Translates short scanned strings for the camera and photo screens, with a cache so a line that
/// leaves and re-enters the frame never costs a second translation.
@MainActor
final class ScanTranslator {
    private let registry: EngineRegistry
    private let router = EngineRouter()
    private let detector = LanguageDetector(candidates: LanguageCatalog.planned.languages)
    private var cache: [String: (text: String, engine: Engine)] = [:]
    private var plans: [String: Engine?] = [:]

    init(registry: EngineRegistry) {
        self.registry = registry
    }

    func clearCache() {
        cache.removeAll()
        plans.removeAll()
    }

    /// `source == nil` detects the language per line (menus often mix languages).
    func translate(_ text: String, source: Language?, target: Language,
                   context: TranslationContext) async -> (text: String, engine: Engine?)? {
        let from = source ?? detector.detect(text) ?? (target == .korean ? .english : .korean)
        if from == target { return (text, nil) }
        let pair = LanguagePair(source: from, target: target)
        let cacheKey = "\(pair)|\(context)|\(text)"
        if let hit = cache[cacheKey] { return (hit.text, hit.engine) }

        let planKey = "\(pair)|\(context)"
        let engine: Engine?
        if let known = plans[planKey] {
            engine = known
        } else {
            engine = router.route(pair, statuses: await registry.statuses(for: pair), context: context).primary
            plans[planKey] = engine
        }
        guard let engine, let output = try? await registry.translate(text, pair: pair, with: engine) else {
            return nil
        }
        cache[cacheKey] = (output, engine)
        return (output, engine)
    }
}

/// Live camera translation (F5): stable lines in page order, translated one by one, never flickering.
@MainActor
@Observable
final class CameraTranslateModel {
    struct Line: Identifiable, Equatable {
        let id: String
        let original: String
        var translation: String?
        var engine: Engine?
        var failed = false
    }

    private(set) var lines: [Line] = []
    private(set) var isPaused = false

    private let translator: ScanTranslator
    private let languages: () -> (source: Language?, target: Language)
    @ObservationIgnored private var stabilizer = TextStabilizer()
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var known: [String: Line] = [:]

    init(translator: ScanTranslator, languages: @escaping () -> (source: Language?, target: Language)) {
        self.translator = translator
        self.languages = languages
    }

    func apply(_ budget: DeviceBudget) {
        stabilizer.maxItems = budget.cameraMaxLines
        stabilizer.requiredDuration = budget.cameraSettleSeconds
    }

    func ingest(_ items: [RecognizedText], now: Date = .now) {
        guard !isPaused else { return }
        let stable = stabilizer.update(items, now: now)
        let next = stable.map { known[$0.key] ?? Line(id: $0.key, original: $0.text) }
        // Only publish real changes so SwiftUI does not re-render the list every frame.
        if next.map(\.id) != lines.map(\.id) {
            lines = next
        }
        startTranslating()
    }

    func togglePause() {
        isPaused.toggle()
    }

    func languagesChanged() {
        worker?.cancel()
        worker = nil
        known.removeAll()
        translator.clearCache()
        lines = lines.map { Line(id: $0.id, original: $0.original) }
        startTranslating()
    }

    func waitForIdle() async {
        await worker?.value
    }

    private func startTranslating() {
        guard worker == nil, lines.contains(where: { $0.translation == nil && !$0.failed }) else { return }
        worker = Task {
            defer { worker = nil }
            while let line = lines.first(where: { $0.translation == nil && !$0.failed }) {
                guard !Task.isCancelled else { return }
                let (source, target) = languages()
                let result = await translator.translate(line.original, source: source, target: target, context: .camera)
                guard !Task.isCancelled else { return }
                var updated = line
                if let result {
                    updated.translation = result.text
                    updated.engine = result.engine
                } else {
                    updated.failed = true
                }
                known[line.id] = updated
                if let index = lines.firstIndex(where: { $0.id == line.id }) {
                    lines[index] = updated
                }
            }
        }
    }
}
