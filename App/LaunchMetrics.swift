import Foundation
import Darwin

/// Time from process start to the first interactive screen. Shown to UI tests only (`-ui-testing`).
enum LaunchMetrics {
    @MainActor private(set) static var firstScreenSeconds: Double?

    /// Debug-only phase log, e.g. `LaunchMetrics.trace("environment")`.
    static func trace(_ label: String) {
        #if DEBUG
        guard ProcessInfo.processInfo.environment["FT_TRACE_LAUNCH"] != nil, let start = processStart() else { return }
        print(String(format: "[launch] %@ %.3f", label, Date().timeIntervalSince(start)))
        #endif
    }

    @MainActor static func markFirstScreen() {
        guard firstScreenSeconds == nil, let start = processStart() else { return }
        firstScreenSeconds = Date().timeIntervalSince(start)
    }

    private static func processStart() -> Date? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.size
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: TimeInterval(start.tv_sec) + TimeInterval(start.tv_usec) / 1_000_000)
    }
}
