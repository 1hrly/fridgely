import ActivityKit
import Foundation

@MainActor
final class CookActivity {
    private static weak var current: CookActivity?
    private var activity: Activity<CookingAttributes>?
    private var finish: (() -> Void)?
    private var atLastStep = false
    private var pending: Task<Void, Never>?

    static func closeOrphans() {
        #if !IPHONE_PREVIEW
        // A terminated cook session no longer owns a reviewable inventory snapshot.
        for previous in Activity<CookingAttributes>.activities {
            Task { await previous.end(nil, dismissalPolicy: .immediate) }
        }
        #endif
    }

    func start(title: String, state: CookingAttributes.ContentState, finish: @escaping () -> Void) {
        #if !IPHONE_PREVIEW
        guard !ProcessInfo.processInfo.arguments.contains("-uiTesting"),
              ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        Self.current?.end()
        let attributes = CookingAttributes(title: title, session: UUID().uuidString)
        activity = try? Activity.request(attributes: attributes, content: content(state), pushType: nil)
        self.finish = finish
        atLastStep = state.step == state.total
        Self.current = self
        #endif
    }

    static func confirm(_ session: String) {
        guard let current, current.activity?.attributes.session == session, current.atLastStep else { return }
        current.finish?()
    }

    func update(_ state: CookingAttributes.ContentState) {
        guard let activity else { return }
        atLastStep = state.step == state.total
        let next = content(state)
        let prior = pending
        pending = Task {
            await prior?.value
            await activity.update(next)
        }
    }

    func end() {
        finish = nil
        guard let activity else { return }
        self.activity = nil
        let prior = pending
        pending = Task {
            await prior?.value
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func content(_ state: CookingAttributes.ContentState) -> ActivityContent<CookingAttributes.ContentState> {
        ActivityContent(state: state, staleDate: max(.now.addingTimeInterval(3600), state.timers.last?.end ?? .now))
    }
}
