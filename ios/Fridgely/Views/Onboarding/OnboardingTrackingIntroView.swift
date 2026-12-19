import SwiftUI

struct OnboardingTrackingIntroView: View {
    @State private var used = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        OnboardingPage(
            title: "Waste less food",
            message: "See what needs eating first. Try marking the berries as used."
        ) {
            GroceryArt(mascot: used ? .fridgePancakes : .fridgeChef)
        } accessory: {
            VStack(spacing: 20) {
                HStack(spacing: 12) {
                    FridgeIcon(used ? .kitCheckCircle : .iconStrawberry, size: 42)
                        .frame(height: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Strawberries").font(FridgeType.label).strikethrough(used)
                        Text(used ? "Used today" : "Expires today")
                            .font(FridgeType.detail)
                            .foregroundStyle(used ? Palette.blue : Freshness.soon.color)
                    }
                    Spacer(minLength: 0)
                    Button {
                        if used { Haptics.tap() } else { Haptics.notify(.success) }
                        withAnimation(reduceMotion ? nil : .snappy) { used.toggle() }
                    } label: {
                        Text(used ? "Undo" : "Used")
                            .font(FridgeType.medium(14, relativeTo: .subheadline))
                            .padding(.horizontal, 15)
                            .frame(minHeight: 44)
                            .foregroundStyle(used ? Palette.blue : Palette.cherry)
                            .background(used ? Palette.sky : Palette.blush, in: Capsule())
                    }
                    .buttonStyle(SetupPressStyle())
                }
                HStack(spacing: 12) {
                    FridgeIcon(.iconMilk, size: 42).frame(height: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Milk").font(FridgeType.label)
                        Text("Expires in 4 days").font(FridgeType.detail).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                }
            }
            .padding(18)
            .softSurface()
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .track)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
