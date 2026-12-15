import Foundation
import FTCore

/// One on-device translation backend. Views and models only see this protocol.
@MainActor
protocol TranslationEngine: AnyObject {
    var engine: Engine { get }
    func status(for pair: LanguagePair) async -> PairStatus
    func translate(_ text: String, pair: LanguagePair) async throws -> String
    /// Downloads whatever the pair needs. May present system UI (Apple Translation).
    func prepare(_ pair: LanguagePair) async throws
    /// Frees memory that can be rebuilt on the next use (iOS memory warning).
    func releaseMemory()
}

extension TranslationEngine {
    func releaseMemory() {}
}

enum TranslationEngineError: Error, Equatable {
    case notReady
    case unsupportedPair
    case emptyResult
}

/// All engines available in this build, queried together for routing and comparison.
@MainActor
final class EngineRegistry {
    let engines: [any TranslationEngine]

    init(engines: [any TranslationEngine]) {
        self.engines = engines
    }

    func releaseMemory() {
        engines.forEach { $0.releaseMemory() }
    }

    func engine(_ kind: Engine) -> (any TranslationEngine)? {
        engines.first { $0.engine == kind }
    }

    func statuses(for pair: LanguagePair) async -> [Engine: PairStatus] {
        var result: [Engine: PairStatus] = [:]
        for engine in engines {
            result[engine.engine] = await engine.status(for: pair)
        }
        return result
    }

    func translate(_ text: String, pair: LanguagePair, with kind: Engine) async throws -> String {
        guard let engine = engine(kind) else { throw TranslationEngineError.notReady }
        let output = try await engine.translate(text, pair: pair)
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TranslationEngineError.emptyResult }
        return trimmed
    }
}
