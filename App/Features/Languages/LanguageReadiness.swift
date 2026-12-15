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

    func readiness(side: LanguagePickerView.Side, anchor: Language) -> [Language: PairStatus]? {
        cache[Self.key(side, anchor)]
    }

    /// Checks every language concurrently. Safe to call repeatedly; one load per key at a time.
    func load(side: LanguagePickerView.Side, anchor: Language) async {
        let key = Self.key(side, anchor)
        if let running = inFlight[key] {
            await running.value
            return
        }
        let registry = registry
        let languages = catalog.languages.filter { $0 != anchor }
        let task = Task { @MainActor in
            // One child task per language: their framework lookups overlap instead of queueing.
            let lookups = languages.map { language in
                let pair = side == .source
                    ? LanguagePair(source: language, target: anchor)
                    : LanguagePair(source: anchor, target: language)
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

    private static func key(_ side: LanguagePickerView.Side, _ anchor: Language) -> String {
        "\(side.rawValue)|\(anchor.code)"
    }
}
