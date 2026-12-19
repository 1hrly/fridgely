import SwiftUI

struct OnboardingWelcomeView: View {
    var body: some View {
        OnboardingPage(
            symbol: "refrigerator.fill",
            showsSkater: true,
            title: "Welcome to Fridgely",
            message: "Know what's in your fridge, and use it before it goes bad."
        )
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .welcome)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
