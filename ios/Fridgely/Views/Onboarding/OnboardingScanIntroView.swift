import SwiftUI

struct OnboardingScanIntroView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scanning = false

    var body: some View {
        OnboardingPage(
            title: "Snap your fridge",
            message: "Take one photo, review what Fridgely spots, and choose what to keep."
        ) {
            ZStack {
                RoundedRectangle(cornerRadius: 34).fill(Setup.ink)
                if !reduceMotion {
                    GeometryReader { geo in
                        Capsule()
                            .fill(Setup.lime)
                            .frame(height: 3)
                            .shadow(color: Setup.lime, radius: 6)
                            .offset(y: geo.size.height * (scanning ? 0.8 : 0.2))
                    }
                    .padding(.horizontal, 24)
                }
                GroceryArt(mascot: .fridgeCamera)
            }
            .onAppear {
                if !reduceMotion {
                    withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) { scanning = true }
                }
            }
        } accessory: {
            Label("You can also add items by hand.", systemImage: "pencil.line")
                .font(.subheadline.weight(.semibold))
                .padding(16)
                .setupSurface()
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .scan)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
