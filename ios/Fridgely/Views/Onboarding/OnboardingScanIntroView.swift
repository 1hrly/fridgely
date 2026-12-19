import SwiftUI

struct OnboardingScanIntroView: View {
    var body: some View {
        OnboardingPage(
            symbol: "camera.viewfinder",
            title: "Snap your fridge",
            message: "Take one photo and Fridgely lists what's inside. No typing, no barcodes."
        )
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .scan)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
