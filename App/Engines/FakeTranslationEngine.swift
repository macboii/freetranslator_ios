import Foundation
import FTCore

/// Deterministic engine for previews, unit tests and UI tests on the simulator,
/// where Apple Translation does not run.
@MainActor
final class FakeTranslationEngine: TranslationEngine {
    let engine: Engine
    var statusProvider: (LanguagePair) -> PairStatus
    var delay: Duration
    var failure: Error?
    private(set) var translateCount = 0

    init(_ engine: Engine,
         delay: Duration = .milliseconds(50),
         status: @escaping (LanguagePair) -> PairStatus = { _ in .ready }) {
        self.engine = engine
        self.delay = delay
        self.statusProvider = status
    }

    func status(for pair: LanguagePair) async -> PairStatus {
        statusProvider(pair)
    }

    func translate(_ text: String, pair: LanguagePair) async throws -> String {
        translateCount += 1
        try await Task.sleep(for: delay)
        if let failure { throw failure }
        guard statusProvider(pair) == .ready else { throw TranslationEngineError.notReady }
        return "\(Self.tag(for: engine)) \(pair.target.code): \(text)"
    }

    func prepare(_ pair: LanguagePair) async throws {
        try await Task.sleep(for: delay)
        let previous = statusProvider
        statusProvider = { candidate in
            candidate == pair ? .ready : previous(candidate)
        }
    }

    static func tag(for engine: Engine) -> String {
        switch engine {
        case .appleHighFidelity: "[HQ]"
        case .appleStandard: "[STD]"
        case .mlKit: "[MLK]"
        case .foundationModels: "[FM]"
        case .localModel(let id): "[\(id)]"
        }
    }

    /// Engines used when the app runs under UI tests: Korean, English and Japanese are ready,
    /// Danish needs a download, everything else is unsupported.
    static func uiTestingSet() -> [FakeTranslationEngine] {
        let ready: Set<String> = ["ko", "en", "ja"]
        let status: (LanguagePair) -> PairStatus = { pair in
            let codes = [pair.source.code, pair.target.code]
            if codes.allSatisfy(ready.contains) { return .ready }
            if codes.allSatisfy({ ready.contains($0) || $0 == "da" }) { return .needsDownload }
            return .unsupported
        }
        return [
            FakeTranslationEngine(.appleHighFidelity, status: status),
            FakeTranslationEngine(.appleStandard, status: status),
            FakeTranslationEngine(.mlKit, delay: .milliseconds(150), status: status),
        ]
    }
}
