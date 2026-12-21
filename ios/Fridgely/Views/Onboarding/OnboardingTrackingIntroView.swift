import SwiftUI

struct OnboardingTrackingIntroView: View {
    @EnvironmentObject private var intro: TourIntro
    @State private var used = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        OnboardingPage(prompt: .track) {
            GroceryArt(mascot: used ? .fridgePancakes : .fridgeBerries)
        } accessory: {
            VStack(spacing: 20) {
                HStack(spacing: DS.itemSpacing) {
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
                    }
                    .buttonStyle(KitButtonStyle(variant: .soft, tone: used ? .info : .danger))
                }
                HStack(spacing: DS.itemSpacing) {
                    FridgeIcon(.iconMilk, size: 42).frame(height: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Milk").font(FridgeType.label)
                        Text("Expires in 4 days").font(FridgeType.detail).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                }
            }
            .padding(DS.cardPadding)
            .softSurface()
        }
        .onChange(of: used) { intro.respond(used ? "used" : "undo", in: .profile) }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .track)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
