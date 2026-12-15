import Foundation
import SwiftData
import FTCore

/// Saves translations to on-device history, merging rapid edits of the same input into one record.
@MainActor
final class HistoryStore {
    /// Held strongly: a ModelContext does not keep its container alive, and using a context whose
    /// container is gone traps inside SwiftData.
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    var isEnabled: () -> Bool
    let limit: Int
    /// Edits within this window that extend or trim the previous input update the same record.
    let mergeWindow: TimeInterval

    private var lastRecord: TranslationRecord?

    init(container: ModelContainer, limit: Int = 1000, mergeWindow: TimeInterval = 30,
         isEnabled: @escaping () -> Bool = { true }) {
        self.container = container
        self.limit = limit
        self.mergeWindow = mergeWindow
        self.isEnabled = isEnabled
    }

    @discardableResult
    func save(source: String, translation: String, pair: LanguagePair, engine: Engine,
              inputMode: String = "text", now: Date = .now) -> TranslationRecord? {
        guard isEnabled() else { return nil }
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let last = lastRecord, last.modelContext != nil,
           shouldMerge(last, with: trimmed, pair: pair, now: now) {
            last.sourceText = trimmed
            last.translatedText = translation
            last.engine = engine.description
            last.updatedAt = now
            try? context.save()
            return last
        }

        let record = TranslationRecord(sourceText: trimmed, translatedText: translation,
                                       sourceLanguage: pair.source.code, targetLanguage: pair.target.code,
                                       engine: engine.description, inputMode: inputMode)
        record.createdAt = now
        record.updatedAt = now
        context.insert(record)
        lastRecord = record
        trimToLimit()
        try? context.save()
        return record
    }

    /// Ends the merge window, e.g. after the user clears the input or switches languages.
    func breakMerge() {
        lastRecord = nil
    }

    func recent(limit: Int) -> [TranslationRecord] {
        var descriptor = FetchDescriptor<TranslationRecord>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        descriptor.fetchLimit = limit
        return (try? context.fetch(descriptor)) ?? []
    }

    func deleteAll() {
        try? context.delete(model: TranslationRecord.self, where: #Predicate { !$0.isFavorite })
        lastRecord = nil
        try? context.save()
    }

    private func shouldMerge(_ last: TranslationRecord, with text: String, pair: LanguagePair, now: Date) -> Bool {
        guard last.sourceLanguage == pair.source.code, last.targetLanguage == pair.target.code,
              now.timeIntervalSince(last.updatedAt) <= mergeWindow else { return false }
        return text.hasPrefix(last.sourceText) || last.sourceText.hasPrefix(text)
    }

    private func trimToLimit() {
        let count = (try? context.fetchCount(FetchDescriptor<TranslationRecord>())) ?? 0
        guard count > limit else { return }
        var descriptor = FetchDescriptor<TranslationRecord>(
            predicate: #Predicate { !$0.isFavorite },
            sortBy: [SortDescriptor(\.updatedAt, order: .forward)])
        descriptor.fetchLimit = count - limit
        for record in (try? context.fetch(descriptor)) ?? [] {
            context.delete(record)
        }
    }
}
