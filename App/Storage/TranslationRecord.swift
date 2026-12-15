import Foundation
import SwiftData

enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [TranslationRecord.self] }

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
}

typealias TranslationRecord = SchemaV1.TranslationRecord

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
