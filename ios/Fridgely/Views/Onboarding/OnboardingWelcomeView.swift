import SwiftUI

struct OnboardingWelcomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flipTrigger = false

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    hero
                        .frame(height: max(248, proxy.size.height * 0.57))
                    VStack(spacing: DS.sectionSpacing) {
                        VStack(spacing: 0) {
                            Text("Good food.")
                                .foregroundStyle(Palette.ink)
                            Text("Less waste.")
                                .foregroundStyle(Palette.cherry)
                        }
                        .font(FridgeType.hero)
                        .tracking(-1)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        Text("See what's in your fridge and what to eat first, before it goes bad.")
                            .font(FridgeType.body)
                            .foregroundStyle(Palette.muted)
                            .lineSpacing(5)
                            .frame(maxWidth: 310)
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, DS.screenPadding)
                    .padding(.vertical, 18)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height * 0.43)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var hero: some View {
        VStack(spacing: DS.itemSpacing) {
            Text("Fridgely")
                .fridgeHeading(FridgeType.medium(24, relativeTo: .title2), color: .accentColor)
                .accessibilityLabel("Welcome to Fridgely")
                .padding(.top, 10)
            Button {
                guard !reduceMotion else { return }
                Haptics.tap()
                flipTrigger.toggle()
            } label: {
                FridgeMark(image: .fridgeWelcome, looping: true)
                    .keyframeAnimator(initialValue: 0.0, trigger: flipTrigger) { art, progress in
                        art.rotation3DEffect(.degrees(360 * progress), axis: (x: 0, y: 1, z: 0))
                            .offset(y: -24 * sin(progress * .pi))
                    } keyframes: { _ in
                        MoveKeyframe(0.0)
                        CubicKeyframe(1.0, duration: 0.65)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(KitPressStyle())
            .accessibilityLabel("Make the skater flip")
            .accessibilityHidden(reduceMotion)
            .frame(maxWidth: 300, maxHeight: .infinity)
            .anchorPreference(key: MascotBounds.self, value: .bounds) { $0 }
            .padding(.vertical, 16)
        }
        .frame(maxWidth: .infinity)
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .welcome)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
