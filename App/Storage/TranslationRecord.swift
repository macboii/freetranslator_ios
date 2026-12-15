import Foundation
import SwiftData

enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [TranslationRecord.self, VocabItem.self, VocabFolder.self] }

    @Model
    final class TranslationRecord {
        var id: UUID
        var sourceText: String
        var translatedText: String
        var sourceLanguage: String
        var targetLanguage: String
        var engine: String
        var inputMode: String
        var isFavorite: Bool
        var createdAt: Date
        var updatedAt: Date
        /// The user's own correction of the result (F1). `translatedText` keeps the engine's output.
        var editedTranslation: String?

        var shownTranslation: String { editedTranslation ?? translatedText }

        init(sourceText: String, translatedText: String, sourceLanguage: String,
             targetLanguage: String, engine: String, inputMode: String = "text") {
            self.id = UUID()
            self.sourceText = sourceText
            self.translatedText = translatedText
            self.sourceLanguage = sourceLanguage
            self.targetLanguage = targetLanguage
            self.engine = engine
            self.inputMode = inputMode
            self.isFavorite = false
            self.createdAt = .now
            self.updatedAt = .now
        }
    }

    /// A saved word or phrase (F7). Phrases double as "my phrasebook" entries.
    @Model
    final class VocabItem {
        var id: UUID
        var term: String
        var meaning: String
        var sourceLanguage: String
        var targetLanguage: String
        var isPhrase: Bool
        var note: String
        var folder: VocabFolder?
        /// Leitner box 1…5.
        var box: Int
        var nextReviewAt: Date
        var createdAt: Date

        init(term: String, meaning: String, sourceLanguage: String, targetLanguage: String,
             isPhrase: Bool, folder: VocabFolder? = nil) {
            self.id = UUID()
            self.term = term
            self.meaning = meaning
            self.sourceLanguage = sourceLanguage
            self.targetLanguage = targetLanguage
            self.isPhrase = isPhrase
            self.note = ""
            self.folder = folder
            self.box = 1
            self.nextReviewAt = .now
            self.createdAt = .now
        }
    }

    @Model
    final class VocabFolder {
        var id: UUID
        var name: String
        var createdAt: Date
        @Relationship(deleteRule: .nullify, inverse: \VocabItem.folder) var items: [VocabItem] = []

        init(name: String) {
            self.id = UUID()
            self.name = name
            self.createdAt = .now
        }
    }
}

typealias TranslationRecord = SchemaV1.TranslationRecord
typealias VocabItem = SchemaV1.VocabItem
typealias VocabFolder = SchemaV1.VocabFolder

enum Persistence {
    static func makeContainer(inMemory: Bool) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        if inMemory {
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true,
                                                   cloudKitDatabase: .none)
            return try ModelContainer(for: schema, configurations: configuration)
        }
        // Application Support does not exist on a fresh install; without it the store cannot be
        // created and history would silently live only in memory.
        let directory = URL.applicationSupportDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // CloudKit stays off: user data never leaves the device.
        let configuration = ModelConfiguration(schema: schema,
                                               url: directory.appending(path: "Translations.store"),
                                               cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: configuration)
    }
}
