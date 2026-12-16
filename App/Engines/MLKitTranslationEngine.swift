import Foundation
import FTCore
#if canImport(MLKitTranslate) && !targetEnvironment(simulator)
import MLKitTranslate
#endif

/// Google ML Kit on-device translation for languages Apple does not cover.
///
/// ML Kit sends usage metrics to Google once initialized (docs/spikes/S2), so nothing here touches
/// the SDK until the user downloads their first ML Kit language. Until then status comes from the
/// planned catalog alone. ML Kit has no arm64 simulator slice, so simulator builds compile it out.
@MainActor
final class MLKitTranslationEngine: TranslationEngine {
    let engine: Engine = .mlKit
    private let defaults: UserDefaults
    private let catalog: LanguageCatalog
    private static let activatedKey = "mlkit.activated"

    #if canImport(MLKitTranslate) && !targetEnvironment(simulator)
    /// One translator in memory at a time: each holds 30–150 MB.
    private var cached: (key: String, translator: Translator)?
    #endif

    init(defaults: UserDefaults = .standard, catalog: LanguageCatalog = .planned) {
        self.defaults = defaults
        self.catalog = catalog
    }

    static var isAvailableInThisBuild: Bool {
        #if canImport(MLKitTranslate) && !targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    private var isActivated: Bool { defaults.bool(forKey: Self.activatedKey) }

    private func supports(_ language: Language) -> Bool {
        catalog.entry(for: language)?.plannedMLKit == true
    }

    func status(for pair: LanguagePair) async -> PairStatus {
        guard Self.isAvailableInThisBuild, supports(pair.source), supports(pair.target) else { return .unsupported }
        guard isActivated else { return .needsDownload }
        #if canImport(MLKitTranslate) && !targetEnvironment(simulator)
        let downloaded = Set(ModelManager.modelManager().downloadedTranslateModels.map(\.language.rawValue))
        let needed = [pair.source, pair.target].map(\.mlKitCode).filter { $0 != "en" }
        return needed.allSatisfy(downloaded.contains) ? .ready : .needsDownload
        #else
        return .unsupported
        #endif
    }

    func translate(_ text: String, pair: LanguagePair) async throws -> String {
        #if canImport(MLKitTranslate) && !targetEnvironment(simulator)
        guard isActivated else { throw TranslationEngineError.notReady }
        let translator = translator(for: pair)
        return try await withCheckedThrowingContinuation { continuation in
            translator.translate(text) { result, error in
                if let result {
                    continuation.resume(returning: result)
                } else {
                    continuation.resume(throwing: error ?? TranslationEngineError.emptyResult)
                }
            }
        }
        #else
        throw TranslationEngineError.notReady
        #endif
    }

    func prepare(_ pair: LanguagePair) async throws {
        #if canImport(MLKitTranslate) && !targetEnvironment(simulator)
        // First ML Kit use: from here on the SDK may send usage metrics (disclosed before download).
        defaults.set(true, forKey: Self.activatedKey)
        let translator = translator(for: pair)
        // Mobile data too (user decision 2026-12-16): tapping Download is the consent, and travellers
        // on roaming or eSIM often have no Wi-Fi; Wi-Fi-only downloads waited forever.
        let conditions = ModelDownloadConditions(allowsCellularAccess: true, allowsBackgroundDownloading: true)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            translator.downloadModelIfNeeded(with: conditions) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
        #else
        throw TranslationEngineError.unsupportedPair
        #endif
    }

    /// Approximate size Google documents per language model; ML Kit does not report real sizes.
    static let approximateModelMegabytes = 30

    /// Downloaded ML Kit languages, English excluded (it is built in). Empty until first activation.
    func downloadedLanguages() -> [Language] {
        #if canImport(MLKitTranslate) && !targetEnvironment(simulator)
        guard isActivated else { return [] }
        let codes = Set(ModelManager.modelManager().downloadedTranslateModels.map(\.language.rawValue))
        return catalog.languages.filter { $0 != .english && codes.contains($0.mlKitCode) && $0.code != "zh-Hant" }
        #else
        return []
        #endif
    }

    func releaseMemory() {
        #if canImport(MLKitTranslate) && !targetEnvironment(simulator)
        cached = nil
        #endif
    }

    func delete(_ language: Language) async throws {
        #if canImport(MLKitTranslate) && !targetEnvironment(simulator)
        cached = nil
        let model = TranslateRemoteModel.translateRemoteModel(language: TranslateLanguage(rawValue: language.mlKitCode))
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            ModelManager.modelManager().deleteDownloadedModel(model) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
        #endif
    }

    #if canImport(MLKitTranslate) && !targetEnvironment(simulator)
    private func translator(for pair: LanguagePair) -> Translator {
        let key = pair.description
        if let cached, cached.key == key { return cached.translator }
        let options = TranslatorOptions(sourceLanguage: TranslateLanguage(rawValue: pair.source.mlKitCode),
                                        targetLanguage: TranslateLanguage(rawValue: pair.target.mlKitCode))
        let translator = Translator.translator(options: options)
        cached = (key, translator)
        return translator
    }
    #endif
}
