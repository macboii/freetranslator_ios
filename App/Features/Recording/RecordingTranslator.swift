import Foundation
import SwiftData
import FTCore

/// Fills in the translations a recording is still missing, one sentence at a time, saving after each.
/// Works on the saved item, so it keeps going after the recording screen closes and picks up again
/// whenever the recording is opened (sentences left when recording stopped mid-translation).
@MainActor
enum RecordingTranslator {
    private static var running: Set<UUID> = []

    static func translateRemaining(_ item: RecordingItem, registry: EngineRegistry, context: ModelContext) async {
        guard item.sourceLanguage != item.targetLanguage, !running.contains(item.id) else { return }
        running.insert(item.id)
        defer { running.remove(item.id) }
        let pair = LanguagePair(source: Language(item.sourceLanguage), target: Language(item.targetLanguage))
        let pending = item.segments.filter { $0.translation == nil && !$0.original.isEmpty }.map(\.id)
        guard !pending.isEmpty,
              let engine = EngineRouter().route(pair, statuses: await registry.statuses(for: pair),
                                                context: .conversation).primary else { return }
        for id in pending {
            if Task.isCancelled { return }
            guard let text = item.segments.first(where: { $0.id == id })?.original,
                  let output = try? await registry.translate(text, pair: pair, with: engine) else { continue }
            // Re-read: the user may have edited or the session may have saved in the meantime.
            var segments = item.segments
            guard let index = segments.firstIndex(where: { $0.id == id }), segments[index].translation == nil else { continue }
            segments[index].translation = output
            segments[index].engine = engine.description
            item.segments = segments
            try? context.save()
        }
    }
}
