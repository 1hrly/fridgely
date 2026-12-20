import SwiftUI

struct OnboardingWelcomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let stage: Int
    @State private var flipTrigger = false
    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    let height = max(248, proxy.size.height * 0.57)
                    let side = min(300, proxy.size.width * 0.74, height - 32)
                    Color.clear
                        .frame(width: side, height: side)
                        .anchorPreference(key: MascotBounds.self, value: .bounds) { $0 }
                        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
                        .overlay {
                            if reduceMotion {
                                FridgeMark(image: .fridgeWelcome).frame(width: side, height: side)
                            } else {
                                SkateTrack(side: side, stage: stage) {
                                    Haptics.tap()
                                    flipTrigger.toggle()
                                }
                                .keyframeAnimator(initialValue: 0.0, trigger: flipTrigger) { art, progress in
                                    art.rotation3DEffect(.degrees(360 * progress), axis: (x: 0, y: 1, z: 0))
                                        .offset(y: -24 * sin(progress * .pi))
                                } keyframes: { _ in
                                    MoveKeyframe(0.0)
                                    CubicKeyframe(1.0, duration: 0.65)
                                }
                                .allowsHitTesting(stage >= 4)
                            }
                        }
                        // The rider stays in front of the greeting bubbles.
                        .zIndex(1)
                    // Sit the headline just below the hill's crest and keep room
                    // under the last line for the greeting bubbles.
                    WelcomeLettering(visible: stage >= 4)
                        .padding(.horizontal, DS.sectionSpacing)
                        .padding(.top, DS.inset)
                        .padding(.bottom, 44)
                        .frame(maxWidth: .infinity, minHeight: proxy.size.height * 0.4, alignment: .top)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .welcome)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
