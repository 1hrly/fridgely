import ActivityKit
import Foundation

// Activity handles aren't Sendable. Resolve them by ID where the async work runs.
extension Activity {
    nonisolated static func endImmediately(id: String) async {
        await activities.first { $0.id == id }?.end(nil, dismissalPolicy: .immediate)
    }

    nonisolated static func update(id: String, content: ActivityContent<Attributes.ContentState>) async {
        await activities.first { $0.id == id }?.update(content)
    }
}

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
            Task { [id = previous.id] in await Activity<CookingAttributes>.endImmediately(id: id) }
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
        guard let id = activity?.id else { return }
        atLastStep = state.step == state.total
        let next = content(state)
        let prior = pending
        pending = Task {
            await prior?.value
            await Activity<CookingAttributes>.update(id: id, content: next)
        }
    }

    func end() {
        finish = nil
        guard let id = activity?.id else { return }
        self.activity = nil
        let prior = pending
        pending = Task {
            await prior?.value
            await Activity<CookingAttributes>.endImmediately(id: id)
        }
    }

    private func content(_ state: CookingAttributes.ContentState) -> ActivityContent<CookingAttributes.ContentState> {
        ActivityContent(state: state, staleDate: max(.now.addingTimeInterval(3600), state.timers.last?.end ?? .now))
    }
}
