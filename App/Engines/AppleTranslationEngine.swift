import Foundation
import Translation
import FTCore
#if canImport(FoundationModels)
import FoundationModels
#endif

@MainActor
final class AppleTranslationEngine: TranslationEngine {
    let engine: Engine
    private let bridge: AppleTranslationBridge

    init(highFidelity: Bool, bridge: AppleTranslationBridge) {
        self.engine = highFidelity ? .appleHighFidelity : .appleStandard
        self.bridge = bridge
    }

    private var isHighFidelity: Bool { engine == .appleHighFidelity }

    func status(for pair: LanguagePair) async -> PairStatus {
        if isHighFidelity, !Self.highFidelityAvailable { return .unsupported }
        return await Self.systemStatus(source: pair.source.code, target: pair.target.code)
    }

    /// `LanguageAvailability` is not Sendable, so it is created and used off the main actor.
    @concurrent
    private nonisolated static func systemStatus(source: String, target: String) async -> PairStatus {
        let status = await LanguageAvailability().status(
            from: Locale.Language(identifier: source),
            to: Locale.Language(identifier: target))
        switch status {
        case .installed: return .ready
        case .supported: return .needsDownload
        case .unsupported: return .unsupported
        @unknown default: return .unsupported
        }
    }

    func translate(_ text: String, pair: LanguagePair) async throws -> String {
        let outputs = try await bridge.translate([text], pair: pair, highFidelity: isHighFidelity)
        guard let first = outputs.first else { throw TranslationEngineError.emptyResult }
        return first
    }

    func prepare(_ pair: LanguagePair) async throws {
        try await bridge.prepare(pair)
    }

    /// highFidelity needs iOS 26.4 and a usable Apple Intelligence model. Otherwise the OS silently
    /// uses lowLatency, which would make the two engines identical in comparison.
    /// Unverified proxy: whether `SystemLanguageModel` availability tracks the translation model is
    /// checked in Phase 0 S1.
    static var highFidelityAvailable: Bool {
        guard #available(iOS 26.4, *) else { return false }
        #if canImport(FoundationModels) && !targetEnvironment(simulator)
        return SystemLanguageModel.default.availability == .available
        #else
        return false
        #endif
    }
}
