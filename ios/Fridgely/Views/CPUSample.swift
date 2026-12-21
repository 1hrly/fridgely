#if IPHONE_PREVIEW
import Foundation
import UIKit

/// Launching the preview with `-cpuSample` logs the app's own CPU use and the phone's thermal
/// state every 10 seconds to `tmp/CPU.txt` in the app container, so heat fixes can be measured
/// on the iPhone without Xcode. The screen stays awake while it samples.
nonisolated enum CPUSample {
    static func startIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("-cpuSample") else { return }
        Task { @MainActor in UIApplication.shared.isIdleTimerDisabled = true }
        let url = FileManager.default.temporaryDirectory.appending(path: "CPU.txt")
        Thread.detachNewThread {
            let start = Date.now
            var last = (cpu: processSeconds(), wall: start)
            var lines = ["seconds,cpu_percent,thermal_state"]
            while true {
                Thread.sleep(forTimeInterval: 10)
                let now = (cpu: processSeconds(), wall: Date.now)
                let percent = (now.cpu - last.cpu) / now.wall.timeIntervalSince(last.wall) * 100
                lines.append(String(format: "%.0f,%.1f,%ld", now.wall.timeIntervalSince(start), percent,
                                    ProcessInfo.processInfo.thermalState.rawValue))
                try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
                last = now
            }
        }
    }

    /// User and system time of every thread in the process.
    private static func processSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let user = Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1e6
        let system = Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1e6
        return user + system
    }
}
#endif
