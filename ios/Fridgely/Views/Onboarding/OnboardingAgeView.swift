import SwiftUI

struct OnboardingAgeView: View {
    let name: String
    @Binding var age: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let ages = 13...100
    private let spacing: CGFloat = 20

    var body: some View {
        OnboardingPage(
            title: "How old are you?",
            message: "Nice to meet you, \(name). Slide the ruler or tap to adjust."
        ) {
            GroceryArt(mascot: .fridgeBirthday)
                .phaseAnimator([false, true], trigger: age) { art, raised in
                    art.scaleEffect(raised && !reduceMotion ? 1.055 : 1, anchor: .bottom)
                } animation: { raised in
                    raised ? .easeOut(duration: 0.12) : .spring(duration: 0.28)
                }
        } accessory: {
            VStack(spacing: 12) {
                HStack {
                    changeButton("Decrease age", delta: -1)
                    Spacer()
                    VStack(spacing: 0) {
                        Text("\(age)")
                            .fridgeHeading(FridgeType.hero.monospacedDigit(), color: .accentColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                            .contentTransition(.numericText())
                        Text("years old")
                            .font(FridgeType.detail)
                            .foregroundStyle(Palette.muted)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Age")
                    .accessibilityValue("\(age) years old")
                    .accessibilityAdjustableAction { direction in
                        let next = age + (direction == .increment ? 1 : -1)
                        if ages.contains(next) { age = next }
                    }
                    Spacer()
                    changeButton("Increase age", delta: 1)
                }
                .padding(.horizontal, 24)
                ruler
            }
            .padding(.vertical, 20)
            .softSurface()
            .onChange(of: age) {
                if age.isMultiple(of: 5) { Haptics.confirm() } else { Haptics.tick() }
            }
        }
    }

    private func changeButton(_ label: String, delta: Int) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy) { age += delta }
        } label: {
            FridgeIcon(delta < 0 ? .iconMinus : .iconPlus, size: 26)
                .foregroundStyle(delta < 0 ? Palette.cherry : Palette.blue)
                .frame(width: 48, height: 48)
                .background(delta < 0 ? Palette.blush : Palette.sky, in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel(label)
        .buttonStyle(SetupPressStyle())
        .opacity(ages.contains(age + delta) ? 1 : 0.35)
        .disabled(!ages.contains(age + delta))
    }

    private var ruler: some View {
        GeometryReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(ages, id: \.self) { year in
                        Capsule()
                            .fill(Palette.ink.opacity(year.isMultiple(of: 5) ? 0.45 : 0.16))
                            .frame(width: 1.5, height: year.isMultiple(of: 5) ? 28 : 14)
                            .frame(width: spacing, height: 42)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, max(0, (proxy.size.width - spacing) / 2), for: .scrollContent)
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: Binding<Int?>(get: { age }, set: { if let value = $0 { age = value } }), anchor: .center)
            .overlay {
                Capsule().fill(Color.accentColor).frame(width: 3, height: 38).allowsHitTesting(false)
            }
        }
        .frame(height: 42)
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .age)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
