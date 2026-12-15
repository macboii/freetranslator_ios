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
        // Never let a translation start a download: the system would show its download sheet from
        // the app root, which crashes when the camera (or any full-screen cover) is on top
        // (device crash 2026-12-15, _UISceneHostingController _setSheetConfiguration:).
        // Downloads happen only through `prepare`, when the user taps Download.
        guard await status(for: pair) == .ready else { throw TranslationEngineError.notReady }
        // iOS 26+: a session limited to installed languages never shows any system UI. The hosted
        // `translationTask` could still raise a remote sheet over the live camera scanner, which
        // crashed the app (device 2026-12-15, UISheetPresentationController _tryToConnectToRemoteSheet).
        if #available(iOS 26.4, *) {
            return try await Self.translateInstalled(text, pair: pair, highFidelity: isHighFidelity)
        } else if #available(iOS 26, *), !isHighFidelity {
            return try await Self.translateInstalled(text, pair: pair, highFidelity: false)
        }
        let outputs = try await bridge.translate([text], pair: pair, highFidelity: isHighFidelity)
        guard let first = outputs.first else { throw TranslationEngineError.emptyResult }
        return first
    }

    /// `TranslationSession` is not Sendable, so it is created and used off the main actor.
    @available(iOS 26, *)
    @concurrent
    private nonisolated static func translateInstalled(_ text: String, pair: LanguagePair,
                                                       highFidelity: Bool) async throws -> String {
        let source = Locale.Language(identifier: pair.source.code)
        let target = Locale.Language(identifier: pair.target.code)
        let session: TranslationSession
        if #available(iOS 26.4, *) {
            session = TranslationSession(installedSource: source, target: target,
                                         preferredStrategy: highFidelity ? .highFidelity : .lowLatency)
        } else {
            session = TranslationSession(installedSource: source, target: target)
        }
        return try await session.translate(text).targetText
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
