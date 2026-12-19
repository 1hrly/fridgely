import SwiftUI

struct OnboardingNotificationsView: View {
    var body: some View {
        OnboardingPage(
            symbol: "bell.badge.fill",
            title: "Answer in one tap",
            message: "Reminders come with Used, Still have it and Tossed buttons, so you never have to open the app."
        )
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .notifications)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
