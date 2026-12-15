import Foundation

/// A translation backend the app can run on device.
public enum Engine: Hashable, Sendable, Codable, CustomStringConvertible {
    /// Apple Translation with `.highFidelity` (Apple Intelligence). iOS 26.4+.
    case appleHighFidelity
    /// Apple Translation with `.lowLatency`, or the pre-26.4 default.
    case appleStandard
    case mlKit
    case foundationModels
    /// A user-downloaded local model, identified by its catalog id (F12).
    case localModel(id: String)

    public var description: String {
        switch self {
        case .appleHighFidelity: "appleHighFidelity"
        case .appleStandard: "appleStandard"
        case .mlKit: "mlKit"
        case .foundationModels: "foundationModels"
        case .localModel(let id): "localModel(\(id))"
        }
    }

    public var isLocalModel: Bool {
        if case .localModel = self { return true }
        return false
    }
}

/// Whether an engine can translate a given pair right now.
public enum PairStatus: Sendable, Equatable {
    case ready
    /// Supported, but language data or a model must be downloaded first.
    case needsDownload
    case unsupported
}

/// Where a translation is requested from. Some surfaces cannot afford heavy engines.
public enum TranslationContext: Sendable {
    case text
    case voice
    case conversation
    case camera
    /// A still photo: can wait, so quality first, but one engine only.
    case photo
    case keyboard

    /// Comparison (F14) is offered only where latency and memory allow it.
    public var allowsComparison: Bool { self == .text }

    /// Camera and keyboard favor speed and memory over fluency (docs/02 §4.1.1).
    public var prefersLowLatency: Bool { self == .camera || self == .keyboard }

    /// Large models stay out of memory-constrained or real-time surfaces.
    public var allowsHeavyEngines: Bool {
        switch self {
        case .text, .voice, .conversation, .photo: true
        case .camera, .keyboard: false
        }
    }
}
