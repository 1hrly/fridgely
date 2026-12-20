import Foundation
import MetricKit

/// Anonymous app health for stats.1hrl.com: one "opened today" ping per day and Apple's
/// MetricKit crash, hang, CPU and disk-write reports. Sends a random install ID, app and
/// iOS versions and the device model only: no account, grocery or personal data.
nonisolated final class HealthReporter: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = HealthReporter()
    private static let installKey = "health_install_id"
    private static let lastLaunchKey = "health_last_launch_day"

    private struct Device: Encodable {
        let install_id: String
        let app_version: String
        let os_version: String
        let device: String
    }

    private struct Diagnostic: Encodable {
        let kind: String
        let signature: String
        let detail: String
        let occurred_at: Int
    }

    private struct Report: Encodable {
        let install_id: String
        let app_version: String
        let os_version: String
        let device: String
        let diagnostics: [Diagnostic]
    }

    private let device: Device = {
        let defaults = UserDefaults.standard
        let id = defaults.string(forKey: installKey) ?? {
            let id = UUID().uuidString.lowercased()
            defaults.set(id, forKey: installKey)
            return id
        }()
        let info = Bundle.main.infoDictionary ?? [:]
        let version = "\(info["CFBundleShortVersionString"] as? String ?? "?") (\(info["CFBundleVersion"] as? String ?? "?"))"
        var system = utsname()
        uname(&system)
        let model = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return Device(install_id: id, app_version: String(version.prefix(64)),
                      os_version: "iOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)", device: String(model.prefix(64)))
    }()

    /// Call once at launch. MetricKit delivers past diagnostics about once a day.
    func start() {
        MXMetricManager.shared.add(self)
        // Reports iOS collected before this launch's subscriber was attached.
        didReceive(MXMetricManager.shared.pastDiagnosticPayloads)
    }

    /// Counts this install as active today. At most one request per day.
    func appOpened() async {
        let day = ISO8601DateFormatter.string(from: .now, timeZone: .gmt, formatOptions: [.withFullDate])
        guard UserDefaults.standard.string(forKey: Self.lastLaunchKey) != day else { return }
        if await post("telemetry/launch", device) { UserDefaults.standard.set(day, forKey: Self.lastLaunchKey) }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let items = payloads.flatMap(Self.diagnostics)
        guard !items.isEmpty else { return }
        let device = device
        Task.detached(priority: .utility) {
            for start in stride(from: 0, to: items.count, by: 20) {
                let chunk = Array(items[start..<min(start + 20, items.count)])
                _ = await self.post("telemetry/diagnostics", Report(install_id: device.install_id, app_version: device.app_version,
                                                                   os_version: device.os_version, device: device.device, diagnostics: chunk))
            }
        }
    }

    private static func diagnostics(in payload: MXDiagnosticPayload) -> [Diagnostic] {
        let at = Int(payload.timeStampEnd.timeIntervalSince1970)
        func item(_ kind: String, _ reason: String, _ diagnostic: MXDiagnostic, _ tree: MXCallStackTree) -> Diagnostic {
            let detail = String(decoding: diagnostic.jsonRepresentation(), as: UTF8.self)
            let signature = [reason, topAppFrame(tree)].compactMap { $0 }.joined(separator: " · ")
            return Diagnostic(kind: kind, signature: String(signature.prefix(300)), detail: String(detail.prefix(16_000)), occurred_at: at)
        }
        var result: [Diagnostic] = []
        for crash in payload.crashDiagnostics ?? [] {
            let reason = crash.terminationReason
                ?? [crash.exceptionType.map { "exception \($0)" }, crash.signal.map { "signal \($0)" }].compactMap { $0 }.joined(separator: ", ")
            result.append(item("crash", reason.isEmpty ? "Crash" : reason, crash, crash.callStackTree))
        }
        for hang in payload.hangDiagnostics ?? [] {
            let seconds = hang.hangDuration.converted(to: .seconds).value
            result.append(item("hang", String(format: "Hang %.1f s", seconds), hang, hang.callStackTree))
        }
        for cpu in payload.cpuExceptionDiagnostics ?? [] {
            result.append(item("cpu", "CPU limit exceeded", cpu, cpu.callStackTree))
        }
        for disk in payload.diskWriteExceptionDiagnostics ?? [] {
            result.append(item("disk", "Disk write limit exceeded", disk, disk.callStackTree))
        }
        return result
    }

    /// First frame inside the app's own binary on the blamed thread, e.g. "Fridgely +0x1a2b3c".
    private static func topAppFrame(_ tree: MXCallStackTree) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: tree.jsonRepresentation()) as? [String: Any],
              let stacks = json["callStacks"] as? [[String: Any]] else { return nil }
        let app = Bundle.main.executableURL?.lastPathComponent ?? "Fridgely"
        let stack = stacks.first { $0["threadAttributed"] as? Bool == true } ?? stacks.first
        var frames = (stack?["callStackRootFrames"] as? [[String: Any]]) ?? []
        var first: String?
        while let frame = frames.first {
            let binary = frame["binaryName"] as? String ?? "?"
            let offset = (frame["offsetIntoBinaryTextSegment"] as? NSNumber)?.intValue ?? 0
            let name = "\(binary) +0x\(String(offset, radix: 16))"
            if first == nil { first = name }
            if binary == app { return name }
            frames = (frame["subFrames"] as? [[String: Any]]) ?? []
        }
        return first
    }

    private func post(_ path: String, _ body: some Encodable) async -> Bool {
        guard !APIClient.baseURL.absoluteString.isEmpty, let data = try? JSONEncoder().encode(body) else { return false }
        var request = URLRequest(url: APIClient.baseURL.appending(path: path))
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return false }
        return (200..<300).contains((response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}
