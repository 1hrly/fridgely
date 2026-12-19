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
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Image(.berry).resizable().scaledToFit().frame(width: 42, height: 48)
                        .opacity(used ? 0.5 : 1)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Strawberries").font(.headline).strikethrough(used)
                        Text(used ? "Used today" : "Expires today")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(used ? Setup.green : Color(hex: 0xAB3D1B))
                    }
                    Spacer(minLength: 0)
                    Button {
                        if used { Haptics.tap() } else { Haptics.notify(.success) }
                        withAnimation(reduceMotion ? nil : .snappy) { used.toggle() }
                    } label: {
                        Text(used ? "Undo" : "Used")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 15)
                            .frame(minHeight: 44)
                            .background(used ? Setup.ink.opacity(0.08) : Setup.lime, in: Capsule())
                    }
                    .buttonStyle(SetupPressStyle())
                }
                Divider()
                HStack(spacing: 12) {
                    Image(.milkCarton).resizable().scaledToFit().frame(width: 42, height: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Milk").font(.headline)
                        Text("Expires in 4 days").font(.subheadline.weight(.medium)).foregroundStyle(Setup.muted)
                    }
                    Spacer()
                }
            }
            .padding(18)
            .setupSurface()
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .track)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
