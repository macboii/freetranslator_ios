import Foundation
import SwiftData
import FTCore

/// Saving, reviewing and organizing vocabulary on device (F7).
@MainActor
final class VocabularyStore {
    /// Held strongly for the same reason as `HistoryStore.container`.
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    private let scheduler = LeitnerScheduler()

    init(container: ModelContainer) {
        self.container = container
    }

    /// Saves a translation. The same term and language pair is kept once (the meaning is refreshed).
    @discardableResult
    func save(term: String, meaning: String, pair: LanguagePair, folder: VocabFolder? = nil,
              isPhrase: Bool? = nil) -> VocabItem {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = pair.source.code
        let target = pair.target.code
        var descriptor = FetchDescriptor<VocabItem>(predicate: #Predicate {
            $0.term == trimmed && $0.sourceLanguage == source && $0.targetLanguage == target
        })
        descriptor.fetchLimit = 1
        if let existing = try? context.fetch(descriptor).first {
            existing.meaning = meaning
            try? context.save()
            return existing
        }
        let item = VocabItem(term: trimmed, meaning: meaning, sourceLanguage: source, targetLanguage: target,
                             isPhrase: isPhrase ?? LeitnerScheduler.isPhrase(trimmed), folder: folder)
        context.insert(item)
        try? context.save()
        return item
    }

    /// Remembers a lookup; looking the same word up again moves it to the top instead of duplicating it.
    func recordLookup(term: String, meaning: String, pair: LanguagePair, limit: Int = 500) {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let source = pair.source.code
        let target = pair.target.code
        var descriptor = FetchDescriptor<LookupRecord>(predicate: #Predicate {
            $0.term == trimmed && $0.sourceLanguage == source && $0.targetLanguage == target
        })
        descriptor.fetchLimit = 1
        if let existing = try? context.fetch(descriptor).first {
            existing.meaning = meaning
            existing.lookedUpAt = .now
        } else {
            context.insert(LookupRecord(term: trimmed, meaning: meaning, sourceLanguage: source, targetLanguage: target))
            var oldest = FetchDescriptor<LookupRecord>(sortBy: [SortDescriptor(\.lookedUpAt, order: .forward)])
            let count = (try? context.fetchCount(FetchDescriptor<LookupRecord>())) ?? 0
            if count > limit {
                oldest.fetchLimit = count - limit
                for record in (try? context.fetch(oldest)) ?? [] { context.delete(record) }
            }
        }
        try? context.save()
    }

    func deleteLookup(_ record: LookupRecord) {
        context.delete(record)
        try? context.save()
    }

    func remove(term: String, pair: LanguagePair) {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = pair.source.code
        let target = pair.target.code
        try? context.delete(model: VocabItem.self, where: #Predicate {
            $0.term == trimmed && $0.sourceLanguage == source && $0.targetLanguage == target
        })
        try? context.save()
    }

    /// The one star (user decision 2026-12-15): starring a translation saves it to Vocabulary and
    /// marks it a favorite in History; un-starring undoes both.
    func setStarred(_ starred: Bool, term: String, meaning: String, pair: LanguagePair) {
        if starred { save(term: term, meaning: meaning, pair: pair) } else { remove(term: term, pair: pair) }
    }

    func contains(term: String, pair: LanguagePair) -> Bool {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = pair.source.code
        let target = pair.target.code
        let descriptor = FetchDescriptor<VocabItem>(predicate: #Predicate {
            $0.term == trimmed && $0.sourceLanguage == source && $0.targetLanguage == target
        })
        return ((try? context.fetchCount(descriptor)) ?? 0) > 0
    }

    func dueItems(now: Date = .now, folder: VocabFolder? = nil) -> [VocabItem] {
        let descriptor = FetchDescriptor<VocabItem>(predicate: #Predicate { $0.nextReviewAt <= now },
                                                    sortBy: [SortDescriptor(\.nextReviewAt)])
        let items = (try? context.fetch(descriptor)) ?? []
        guard let folder else { return items }
        return items.filter { $0.folder?.id == folder.id }
    }

    func record(_ item: VocabItem, knewIt: Bool, now: Date = .now) {
        let result = scheduler.review(box: item.box, knewIt: knewIt, now: now)
        item.box = result.box
        item.nextReviewAt = result.nextReview
        try? context.save()
    }

    func delete(_ item: VocabItem) {
        context.delete(item)
        try? context.save()
    }

    @discardableResult
    func makeFolder(named name: String) -> VocabFolder {
        let folder = VocabFolder(name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        context.insert(folder)
        try? context.save()
        return folder
    }
}
