#if IPHONE_PREVIEW
import SwiftUI
import UIKit

// Drive the mounted buttons through their SwiftUI configurations, without synthesizing touches.
private struct CheckPress: PrimitiveButtonStyle {
    let name: String
    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(KitPressStyle())
            .onReceive(NotificationCenter.default.publisher(for: InteractionCheck.press)) { note in
                guard note.object as? String == name else { return }
                configuration.trigger()
            }
    }
}

extension View {
    @ViewBuilder func interactionCheck(_ name: String) -> some View {
        if InteractionCheck.enabled {
            buttonStyle(CheckPress(name: name))
        } else {
            self
        }
    }
}

enum InteractionCheck {
    static let enabled = ["-uiTesting", "-screenCheck", "-interactionCheck"].allSatisfy {
        ProcessInfo.processInfo.arguments.contains($0)
    }
    static let press = Notification.Name("FridgelyPreviewPress")

    static func run(in folder: URL, addStock: () throws -> Void) async throws {
        try await Task.sleep(for: .milliseconds(900))
        guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })?.keyWindow else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
        var log = ""
        func record(_ line: String) throws {
            log += line + "\n"
            try log.write(to: folder.appending(path: "Interactions.txt"), atomically: true, encoding: .utf8)
        }
        func capture(_ name: String) throws {
            let image = renderer.image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
            try image.pngData()?.write(to: folder.appending(path: name + ".png"), options: .atomic)
            try record(name)
        }
        func scrollView(_ view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView, scroll.refreshControl != nil { return scroll }
            for child in view.subviews {
                if let match = scrollView(child) { return match }
            }
            return nil
        }
        func refresh(_ name: String) async throws {
            guard let scroll = scrollView(window), let control = scroll.refreshControl else {
                try record("Missing refresh control on " + name)
                return
            }
            try record("\(name) bounce=\(scroll.bounces) alwaysVertical=\(scroll.alwaysBounceVertical) targets=\(control.allTargets.count)")
            let rest = CGPoint(x: 0, y: -scroll.adjustedContentInset.top)
            scroll.setContentOffset(CGPoint(x: 0, y: rest.y - 100), animated: true)
            try await Task.sleep(for: .milliseconds(350))
            control.beginRefreshing()
            let start = ContinuousClock.now
            control.sendActions(for: .valueChanged)
            scroll.setContentOffset(rest, animated: true)
            for time in [240, 380, 820, 1280, 1750, 2180, 2410, 2630, 2780, 2920, 3080, 3230, 3600] {
                try await Task.sleep(until: start.advanced(by: .milliseconds(time)), clock: .continuous)
                try capture("\(name)-\(time)")
            }
            try record("\(name) refreshing=\(control.isRefreshing) offset=\(scroll.contentOffset.y)")
        }
        try capture("Before")
        try await refresh("Empty")
        try await refresh("Repeat")
        try addStock()
        try await Task.sleep(for: .milliseconds(550))
        try capture("Added")
        try await refresh("JustAdded")
        for name in ["List", "Scan", "Meals", "Ask", "Done", "Ask", "Fridge"] {
            NotificationCenter.default.post(name: press, object: name)
            try await Task.sleep(for: .milliseconds(65))
            try capture(name + "-leaving")
            try await Task.sleep(for: .milliseconds(135))
            try capture(name + "-motion")
            try await Task.sleep(for: .milliseconds(650))
            try capture(name)
        }
        try await refresh("Stocked")
        try record("Finished")
    }
}
#endif
