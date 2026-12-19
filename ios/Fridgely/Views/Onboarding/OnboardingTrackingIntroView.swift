import SwiftUI

struct OnboardingTrackingIntroView: View {
    var body: some View {
        OnboardingPage(
            symbol: "leaf.fill",
            title: "Waste less food",
            message: "See what's expiring soon and get recipe ideas that use it up first."
        )
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .track)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
