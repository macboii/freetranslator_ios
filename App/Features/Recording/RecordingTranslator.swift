import Foundation
import SwiftData
import FTCore

/// Fills in the translations a recording is still missing, one sentence at a time, saving after each.
/// Works on the saved item, so it keeps going after the recording screen closes and picks up again
/// whenever the recording is opened (sentences left when recording stopped mid-translation).
@MainActor
enum RecordingTranslator {
    private static var running: Set<String> = []

    /// A language version that cannot be made until a language is downloaded.
    struct NeedsDownload: Equatable {
        let engine: Engine
        let pair: LanguagePair
    }

    /// Fills every language version (or only `language`). Returns what must be downloaded first, if anything.
    @discardableResult
    static func translateRemaining(_ item: RecordingItem, language: String? = nil, registry: EngineRegistry,
                                   context: ModelContext) async -> NeedsDownload? {
        let languages = language.map { [$0] } ?? item.translationLanguages
        var missing: NeedsDownload?
        for code in languages {
            if let needed = await translate(item, into: code, registry: registry, context: context), missing == nil {
                missing = needed
            }
        }
        return missing
    }

    private static func translate(_ item: RecordingItem, into code: String, registry: EngineRegistry,
                                  context: ModelContext) async -> NeedsDownload? {
        let key = "\(item.id)|\(code)"
        guard code != item.sourceLanguage, !running.contains(key) else { return nil }
        running.insert(key)
        defer { running.remove(key) }
        let main = Language(item.sourceLanguage), target = Language(code), primary = item.targetLanguage
        let pending = item.segments.filter { $0.translation(in: code, primary: primary) == nil && !$0.original.isEmpty }.map(\.id)
        var engines: [LanguagePair: Engine] = [:]
        for id in pending {
            if Task.isCancelled { return nil }
            guard let segment = item.segments.first(where: { $0.id == id }) else { continue }
            // Mixed-language recordings: each sentence from its own language; a sentence already in
            // the target language goes to the recording's main language instead.
            let spoken = segment.language.map(Language.init) ?? main
            let pair = LanguagePair(source: spoken, target: spoken == target ? main : target)
            guard !pair.isIdentity else { continue }
            if engines[pair] == nil {
                let plan = EngineRouter().route(pair, statuses: await registry.statuses(for: pair), context: .conversation)
                guard let engine = plan.primary else {
                    if let download = plan.downloadable.first { return NeedsDownload(engine: download, pair: pair) }
                    continue
                }
                engines[pair] = engine
            }
            guard let engine = engines[pair],
                  let output = try? await registry.translate(segment.original, pair: pair, with: engine) else { continue }
            // Re-read: the user may have edited or the session may have saved in the meantime.
            var segments = item.segments
            guard let index = segments.firstIndex(where: { $0.id == id }),
                  segments[index].translation(in: code, primary: primary) == nil else { continue }
            segments[index].setTranslation(output, in: code, primary: primary)
            if code == primary { segments[index].engine = engine.description }
            item.segments = segments
            try? context.save()
        }
        return nil
    }
}
