import Foundation
import SwiftData

enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [TranslationRecord.self, VocabItem.self, VocabFolder.self, RecordingItem.self]
    }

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

    /// A recording with its transcript and translations (F27).
    @Model
    final class RecordingItem {
        var id: UUID
        var title: String
        var createdAt: Date
        var duration: TimeInterval
        var sourceLanguage: String
        var targetLanguage: String
        /// File name inside `RecordingStore.directory`; nil once the user deletes the audio.
        var audioFileName: String?
        var segmentsData: Data
        var summaryData: Data?

        init(id: UUID = UUID(), title: String, duration: TimeInterval, sourceLanguage: String,
             targetLanguage: String, audioFileName: String?, segments: [RecordingSegment]) {
            self.id = id
            self.title = title
            self.createdAt = .now
            self.duration = duration
            self.sourceLanguage = sourceLanguage
            self.targetLanguage = targetLanguage
            self.audioFileName = audioFileName
            self.segmentsData = (try? JSONEncoder().encode(segments)) ?? Data()
        }

        var segments: [RecordingSegment] {
            get { (try? JSONDecoder().decode([RecordingSegment].self, from: segmentsData)) ?? [] }
            set { segmentsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
        }

        var summary: RecordingSummary? {
            get { summaryData.flatMap { try? JSONDecoder().decode(RecordingSummary.self, from: $0) } }
            set { summaryData = newValue.flatMap { try? JSONEncoder().encode($0) } }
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
typealias RecordingItem = SchemaV1.RecordingItem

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
