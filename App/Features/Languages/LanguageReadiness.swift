import Foundation
import FTCore

/// Which languages are ready, per side and anchor language, cached so the picker opens complete
/// and never re-sorts under the user's finger.
@MainActor
@Observable
final class LanguageReadiness {
    private(set) var cache: [String: [Language: PairStatus]] = [:]
    @ObservationIgnored private var inFlight: [String: Task<Void, Never>] = [:]
    private let registry: EngineRegistry
    private let catalog: LanguageCatalog

    init(registry: EngineRegistry, catalog: LanguageCatalog = .planned) {
        self.registry = registry
        self.catalog = catalog
    }

    func readiness(side: LanguagePickerView.Side, anchor: Language,
                   includeAnchor: Bool = false) -> [Language: PairStatus]? {
        cache[Self.key(side, anchor, includeAnchor)]
    }

    /// Checks every language concurrently. Safe to call repeatedly; one load per key at a time.
    /// `includeAnchor`: the anchor is only a guess (auto detect), so it is listed too, checked
    /// against another language (user report 2026-12-16: no Korean among the targets).
    func load(side: LanguagePickerView.Side, anchor: Language, includeAnchor: Bool = false) async {
        let key = Self.key(side, anchor, includeAnchor)
        if let running = inFlight[key] {
            await running.value
            return
        }
        let registry = registry
        let languages = catalog.languages.filter { includeAnchor || $0 != anchor }
        let task = Task { @MainActor in
            // One child task per language: their framework lookups overlap instead of queueing.
            let lookups = languages.map { language in
                let other = language != anchor ? anchor : (anchor == .korean ? .english : .korean)
                let pair = side == .source
                    ? LanguagePair(source: language, target: other)
                    : LanguagePair(source: other, target: language)
                return (language, Task { await registry.statuses(for: pair) })
            }
            var result: [Language: PairStatus] = [:]
            for lookup in lookups {
                let statuses = await lookup.1.value
                if statuses.values.contains(.ready) {
                    result[lookup.0] = .ready
                } else if statuses.values.contains(.needsDownload) {
                    result[lookup.0] = .needsDownload
                }
            }
            self.cache[key] = result
        }
        inFlight[key] = task
        await task.value
        inFlight[key] = nil
    }

    /// After a download the answers change; drop everything and let the next open reload.
    func invalidate() {
        cache.removeAll()
    }

    private static func key(_ side: LanguagePickerView.Side, _ anchor: Language, _ includeAnchor: Bool) -> String {
        "\(side.rawValue)|\(anchor.code)|\(includeAnchor)"
    }
}
