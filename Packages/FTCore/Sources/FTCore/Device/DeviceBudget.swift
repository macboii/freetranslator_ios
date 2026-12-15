import Foundation

/// How much work a device can take right now, from its memory and current heat (user request
/// 2026-12-15: "limits per device"). Pure function of its inputs so it is tested without devices.
public struct DeviceBudget: Sendable, Equatable {
    public enum Heat: Int, Sendable, Comparable {
        case nominal, fair, serious, critical
        public static func < (lhs: Heat, rhs: Heat) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Lines the live camera translates at once.
    public let cameraMaxLines: Int
    /// Seconds a camera line must stay still before it is translated (longer = less work).
    public let cameraSettleSeconds: Double
    /// Other engines run when the user taps Compare.
    public let maxComparisonEngines: Int
    /// Pages read and translated per document part.
    public let documentPagesPerPart: Int
    /// Translate each recorded sentence live, or let translation catch up later.
    public let translateRecordingLive: Bool
    /// Refine, AI word senses and summaries (only meaningful on Apple Intelligence devices).
    public let allowsOnDeviceAI: Bool
    /// The device is hot enough that the user should be told features are slowed.
    public let isThrottled: Bool

    public init(memoryBytes: UInt64, heat: Heat) {
        let lowMemory = memoryBytes < 5 * 1_073_741_824   // 4 GB-class devices (XS, XR, 11, SE 2/3)
        let hot = heat >= .serious
        let critical = heat == .critical
        cameraMaxLines = critical ? 4 : (hot || lowMemory ? 8 : 12)
        cameraSettleSeconds = critical ? 1.5 : (hot ? 1.0 : 0.5)
        maxComparisonEngines = hot ? 0 : (lowMemory ? 1 : 3)
        documentPagesPerPart = critical ? 5 : (hot || lowMemory ? 10 : 20)
        translateRecordingLive = !hot
        allowsOnDeviceAI = !hot
        isThrottled = hot
    }

    public static func heat(from state: ProcessInfo.ThermalState) -> Heat {
        switch state {
        case .nominal: .nominal
        case .fair: .fair
        case .serious: .serious
        case .critical: .critical
        @unknown default: .serious
        }
    }
}
