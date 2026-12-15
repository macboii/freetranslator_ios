import Foundation
import FTCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple Intelligence's on-device language model as a translator, offered in comparison (F14).
/// Hidden entirely where the model is unavailable (device, setting, or language).
@MainActor
final class FoundationModelsTranslationEngine: TranslationEngine {
    let engine: Engine = .foundationModels
    private let catalog: LanguageCatalog

    init(catalog: LanguageCatalog = .planned) {
        self.catalog = catalog
    }

    func status(for pair: LanguagePair) async -> PairStatus {
        guard Self.isModelAvailable,
              catalog.entry(for: pair.source)?.plannedFoundationModels == true,
              catalog.entry(for: pair.target)?.plannedFoundationModels == true else { return .unsupported }
        return .ready
    }

    func translate(_ text: String, pair: LanguagePair) async throws -> String {
        #if canImport(FoundationModels)
        guard #available(iOS 26, *), Self.isModelAvailable else { throw TranslationEngineError.notReady }
        return try await Self.generate(text, source: Self.englishName(pair.source), target: Self.englishName(pair.target))
        #else
        throw TranslationEngineError.notReady
        #endif
    }

    func prepare(_ pair: LanguagePair) async throws {
        // The model is managed by iOS (Settings > Apple Intelligence); there is nothing to download here.
        throw TranslationEngineError.unsupportedPair
    }

    static var isModelAvailable: Bool {
        #if canImport(FoundationModels)
        guard #available(iOS 26, *) else { return false }
        return SystemLanguageModel.default.availability == .available
        #else
        return false
        #endif
    }

    private static func englishName(_ language: Language) -> String {
        Locale(identifier: "en").localizedString(forIdentifier: language.code) ?? language.code
    }

    #if canImport(FoundationModels)
    /// The session is not Sendable, so it is created and used inside one off-main call.
    @available(iOS 26, *)
    @concurrent
    private nonisolated static func generate(_ text: String, source: String, target: String) async throws -> String {
        let session = LanguageModelSession(instructions: """
            You are a professional translator. Translate the user's text from \(source) to \(target).
            Keep the meaning, tone and politeness level. Output only the translation: \
            no quotes, notes, explanations or alternatives.
            """)
        let options = GenerationOptions(temperature: 0.2)
        let response = try await session.respond(to: text, options: options)
        return response.content.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”")))
    }
    #endif
}
