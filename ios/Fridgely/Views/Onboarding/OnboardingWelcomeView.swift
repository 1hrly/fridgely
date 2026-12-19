import SwiftUI

struct OnboardingWelcomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let stage: Int
    @State private var flipTrigger = false

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    hero
                        .frame(height: max(248, proxy.size.height * 0.57))
                        .offset(x: stage >= 3 ? 0 : -proxy.size.width)
                        .allowsHitTesting(stage >= 4)
                    WelcomeLettering(writing: stage >= 4)
                        .padding(.horizontal, DS.sectionSpacing)
                        .padding(.top, DS.sectionSpacing)
                        .frame(maxWidth: .infinity, minHeight: proxy.size.height * 0.4)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var hero: some View {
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
        .frame(maxWidth: .infinity)
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .welcome)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
