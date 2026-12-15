import Foundation

/// The engines to use for one translation request.
public struct RoutePlan: Sendable, Equatable {
    /// The engine that produces the main result. `nil` when nothing can translate the pair now.
    public let primary: Engine?
    /// Other ready engines, in order, for comparison (F14). Empty when the context disallows comparison.
    public let alternatives: [Engine]
    /// Engines that could translate the pair after a download. Used for "download to compare" hints.
    public let downloadable: [Engine]

    public init(primary: Engine?, alternatives: [Engine], downloadable: [Engine]) {
        self.primary = primary
        self.alternatives = alternatives
        self.downloadable = downloadable
    }

    public var isTranslatable: Bool { primary != nil }
}

/// Picks engines for a language pair. Pure function of its inputs so it can be tested without devices.
///
/// The default order is a placeholder until Phase 0 (S3, S7) decides the real ranking.
public struct EngineRouter: Sendable {
    /// Engine families from most to least preferred. Local models expand in place of `.localModel`.
    /// Foundation Models is not a translation engine (user decision 2026-12-15); it only refines,
    /// summarizes and explains. Pass it explicitly in `priority` for experiments (S3).
    public var priority: [Engine]

    public init(priority: [Engine] = EngineRouter.defaultPriority) {
        self.priority = priority
    }

    public static let defaultPriority: [Engine] = [
        .appleHighFidelity,
        .appleStandard,
        .localModel(id: "*"),
        .mlKit,
    ]

    /// - Parameters:
    ///   - statuses: status of each known engine for this pair. Missing engines count as unsupported.
    ///   - preferred: the engine the user last picked for this pair, moved first when ready.
    public func route(
        _ pair: LanguagePair,
        statuses: [Engine: PairStatus],
        context: TranslationContext = .text,
        preferred: Engine? = nil
    ) -> RoutePlan {
        guard !pair.isIdentity else {
            return RoutePlan(primary: nil, alternatives: [], downloadable: [])
        }

        let candidates = orderedCandidates(statuses: statuses, context: context)
        var ready = candidates.filter { statuses[$0] == .ready }
        let downloadable = candidates.filter { statuses[$0] == .needsDownload }

        // highFidelity silently falls back to lowLatency inside the OS, so when both report ready
        // they are distinct only on Apple Intelligence devices; keep both for comparison there.
        if context.prefersLowLatency, ready.contains(.appleStandard) {
            ready.removeAll { $0 == .appleHighFidelity }
        }

        if let preferred, ready.contains(preferred), allowed(preferred, in: context) {
            ready.removeAll { $0 == preferred }
            ready.insert(preferred, at: 0)
        }

        let primary = ready.first
        let alternatives = context.allowsComparison ? Array(ready.dropFirst()) : []
        return RoutePlan(primary: primary, alternatives: alternatives,
                         downloadable: context.allowsComparison ? downloadable : [])
    }

    private func orderedCandidates(statuses: [Engine: PairStatus], context: TranslationContext) -> [Engine] {
        var result: [Engine] = []
        for family in priority {
            if case .localModel = family {
                let models = statuses.keys.filter(\.isLocalModel).sorted { $0.description < $1.description }
                result.append(contentsOf: models)
            } else {
                result.append(family)
            }
        }
        if context.prefersLowLatency, let index = result.firstIndex(of: .appleStandard) {
            // Prefer lowLatency first on camera and keyboard.
            result.remove(at: index)
            result.insert(.appleStandard, at: 0)
        }
        return result.filter { allowed($0, in: context) }
    }

    private func allowed(_ engine: Engine, in context: TranslationContext) -> Bool {
        switch engine {
        case .localModel, .foundationModels:
            return context.allowsHeavyEngines
        case .mlKit:
            // ML Kit loads 30-150 MB per translator; the keyboard extension cannot afford it.
            return context != .keyboard
        case .appleHighFidelity, .appleStandard:
            return true
        }
    }
}
