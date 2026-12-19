import SwiftUI

struct OnboardingWelcomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let stage: Int
    @State private var flipTrigger = false
    @GestureState private var dragging = false
    @State private var ride: CGFloat = 0
    @State private var breeze: CGFloat = 0
    @State private var lastMove: ContinuousClock.Instant?

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    let height = max(248, proxy.size.height * 0.57)
                    let side = min(300, proxy.size.width * 0.74, height - 32)
                    let limit = max(0, (proxy.size.width - side * 0.96) / 2)
                    hero
                        .frame(width: side, height: side)
                        .modifier(SkateArrival(travel: stage >= 3 ? ride * limit : -(proxy.size.width + side) / 2,
                                               breeze: breeze, side: side))
                        .keyframeAnimator(initialValue: 0.0, trigger: flipTrigger) { art, progress in
                            art.rotation3DEffect(.degrees(360 * progress), axis: (x: 0, y: 1, z: 0))
                                .offset(y: -24 * sin(progress * .pi))
                        } keyframes: { _ in
                            MoveKeyframe(0.0)
                            CubicKeyframe(1.0, duration: 0.65)
                        }
                        .anchorPreference(key: MascotBounds.self, value: .bounds) { $0 }
                        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
                        .contentShape(Rectangle())
                        .simultaneousGesture(skate(limit: limit))
                        .onChange(of: dragging) { _, active in
                            if !active { settle() }
                        }
                        .task(id: lastMove) {
                            guard lastMove != nil else { return }
                            do { try await Task.sleep(for: .milliseconds(85)) } catch { return }
                            withAnimation(.easeOut(duration: 0.16)) { breeze = 0 }
                        }
                        .allowsHitTesting(stage >= 4)
                        #if IPHONE_PREVIEW
                        .onReceive(NotificationCenter.default.publisher(for: InteractionCheck.press)) { note in
                            guard ProcessInfo.processInfo.arguments.contains("-welcomeCheck"),
                                  ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return }
                            switch note.object as? String {
                            case "Left": steer(-1, speed: -360)
                            case "Right": steer(1, speed: 420)
                            case "Release": settle()
                            default: break
                            }
                        }
                        #endif
                    WelcomeLettering(writing: stage >= 4)
                        .padding(.horizontal, DS.sectionSpacing)
                        .padding(.top, DS.sectionSpacing)
                        .frame(maxWidth: .infinity, minHeight: proxy.size.height * 0.4)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func skate(limit: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($dragging) { _, active, _ in active = true }
            .onChanged { value in
                guard stage >= 4, !reduceMotion, limit > 0,
                      abs(value.translation.width) > abs(value.translation.height) else { return }
                steer(value.translation.width / limit, speed: value.velocity.width)
            }
    }

    private func steer(_ fraction: CGFloat, speed: CGFloat) {
        guard !reduceMotion else { return }
        let position = min(1, max(-1, fraction))
        guard ride != position else { return }
        ride = position
        lastMove = .now
        withAnimation(speed * breeze < 0 ? nil : .easeOut(duration: 0.07)) {
            breeze = min(1, max(-1, speed / 400))
        }
    }

    private func settle() {
        guard ride != 0 || breeze != 0 else { return }
        lastMove = nil
        withAnimation(.smooth(duration: 0.52)) { ride = 0 }
        withAnimation(.easeOut(duration: 0.22)) { breeze = 0 }
    }

    private func flip() {
        guard !reduceMotion else { return }
        Haptics.tap()
        flipTrigger.toggle()
    }

    private var hero: some View {
        FridgeMark(image: .fridgeWelcome, looping: true)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture(perform: flip)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Make the skater flip")
            .accessibilityHint("Drag left or right to ride along the hill.")
            .accessibilityAction { flip() }
            .accessibilityAction(named: "Ride left") { rideOnce(-1) }
            .accessibilityAction(named: "Ride right") { rideOnce(1) }
            .accessibilityHidden(reduceMotion)
    }

    private func rideOnce(_ direction: CGFloat) {
        withAnimation(.easeOut(duration: 0.35)) {
            steer(direction, speed: direction * 320)
        } completion: {
            if !dragging { settle() }
        }
    }
}

// Wheel centers and radii match the 400-unit Welcome artwork. Distance drives
// wheel rotation, so the bearings slow down at the same rate as the board.
private struct SkateArrival: AnimatableModifier {
    var travel: CGFloat
    var breeze: CGFloat
    let side: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(travel, breeze) }
        set { travel = newValue.first; breeze = newValue.second }
    }

    func body(content: Content) -> some View {
        let unit = side / 400
        let back = SkateHill.drop(travel - 82 * unit, side: side)
        let front = SkateHill.drop(travel + 71 * unit, side: side)
        let slope = atan2(front - back, 153 * unit)
        content
            .background {
                Canvas { context, _ in
                    let force = abs(breeze)
                    guard force > 0.01 else { return }
                    let direction: CGFloat = breeze > 0 ? 1 : -1
                    context.opacity = Double(force) * 0.9
                    context.translateBy(x: side / 2, y: 0)
                    context.scaleBy(x: -direction * unit, y: unit)
                    for (i, y) in [CGFloat(127), 160, 225, 280, 340].enumerated() {
                        let phase = CGFloat(i) * 2.4 + travel / 17
                        let x = 144 + 15 * sin(phase)
                        let length = (i.isMultiple(of: 2) ? 96.0 : 60.0) * force
                        var line = Path()
                        line.move(to: CGPoint(x: x, y: y))
                        line.addQuadCurve(to: CGPoint(x: x + length, y: y - 8),
                                          control: CGPoint(x: x + length / 2, y: y + 10 * cos(phase)))
                        context.stroke(line, with: .color(i == 1 ? Palette.honey : .white),
                                       style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    }
                }
                .allowsHitTesting(false)
            }
            .overlay {
                Canvas { context, _ in
                    for x: CGFloat in [118, 271] {
                        let center = CGPoint(x: x * unit, y: 366 * unit)
                        let spin = travel / (13 * unit)
                        let hub = CGRect(x: center.x - 7 * unit, y: center.y - 7 * unit,
                                         width: 14 * unit, height: 14 * unit)
                        context.fill(Path(ellipseIn: hub), with: .color(Color(hex: 0x52BE98)))
                        let dot = CGRect(x: center.x + 4.5 * unit * cos(spin) - 2.5 * unit,
                                         y: center.y + 4.5 * unit * sin(spin) - 2.5 * unit,
                                         width: 5 * unit, height: 5 * unit)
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
