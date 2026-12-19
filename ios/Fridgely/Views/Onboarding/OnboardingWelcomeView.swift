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
                    let side = min(300, proxy.size.width, height - 32)
                    hero
                        .frame(width: side, height: side)
                        .modifier(SkateArrival(travel: stage >= 3 ? 0 : -(proxy.size.width + side) / 2, side: side))
                        .keyframeAnimator(initialValue: 0.0, trigger: flipTrigger) { art, progress in
                            art.rotation3DEffect(.degrees(360 * progress), axis: (x: 0, y: 1, z: 0))
                                .offset(y: -24 * sin(progress * .pi))
                        } keyframes: { _ in
                            MoveKeyframe(0.0)
                            CubicKeyframe(1.0, duration: 0.65)
                        }
                        .anchorPreference(key: MascotBounds.self, value: .bounds) { $0 }
                        .frame(height: height)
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
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(KitPressStyle())
        .accessibilityLabel("Make the skater flip")
        .accessibilityHidden(reduceMotion)
    }
}

// Wheel centers and radii match the 400-unit Welcome artwork. Distance drives
// wheel rotation, so the bearings slow down at the same rate as the board.
private struct SkateArrival: AnimatableModifier {
    var travel: CGFloat
    let side: CGFloat
    var animatableData: CGFloat {
        get { travel }
        set { travel = newValue }
    }

    func body(content: Content) -> some View {
        let unit = side / 400
        let back = SkateHill.drop(travel - 82 * unit, side: side)
        let front = SkateHill.drop(travel + 71 * unit, side: side)
        let slope = atan2(front - back, 153 * unit)
        content
            .overlay {
                Canvas { context, _ in
                    for x: CGFloat in [118, 271] {
                        let center = CGPoint(x: x * unit, y: 366 * unit)
                        let spin = travel / (13 * unit)
                        let hub = CGRect(x: center.x - 7 * unit, y: center.y - 7 * unit,
                                         width: 14 * unit, height: 14 * unit)
                        context.fill(Path(ellipseIn: hub), with: .color(Color(hex: 0x52BE98)))
                        let dot = CGRect(x: center.x + 4 * unit * cos(spin) - 2 * unit,
                                         y: center.y + 4 * unit * sin(spin) - 2 * unit,
                                         width: 4 * unit, height: 4 * unit)
                        context.fill(Path(ellipseIn: dot), with: .color(.white))
                    }
                }.allowsHitTesting(false)
            }
            .rotationEffect(.radians(Double(slope)), anchor: UnitPoint(x: 0.48625, y: 0.9475))
            .offset(x: travel, y: (back + front) / 2)
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .welcome)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
