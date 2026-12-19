import SwiftUI

struct OnboardingScanIntroView: View {
    var body: some View {
        OnboardingPage(
            title: "Snap your fridge",
            message: "Take one photo, review what Fridgely spots, and choose what to keep."
        ) {
            GroceryArt(mascot: .fridgeCamera)
        } accessory: {
            Label("You can also add items by hand.", systemImage: "pencil.line")
                .font(FridgeType.detail)
                .foregroundStyle(Palette.muted)
                .padding(.vertical, 12)
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .scan)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
