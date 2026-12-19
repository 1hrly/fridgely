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
                    changeButton("Decrease age", symbol: "minus", delta: -1)
                    Spacer()
                    VStack(spacing: 0) {
                        Text("\(age)")
                            .font(.system(size: 58, weight: .black, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText())
                        Text("years old")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Setup.muted)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Age")
                    .accessibilityValue("\(age) years old")
                    .accessibilityAdjustableAction { direction in
                        let next = age + (direction == .increment ? 1 : -1)
                        if ages.contains(next) { age = next }
                    }
                    Spacer()
                    changeButton("Increase age", symbol: "plus", delta: 1)
                }
                .padding(.horizontal, 24)
                ruler
            }
            .padding(.vertical, 20)
            .setupSurface()
            .onChange(of: age) {
                if age.isMultiple(of: 5) { Haptics.confirm() } else { Haptics.tick() }
            }
        }
    }

    private func changeButton(_ label: String, symbol: String, delta: Int) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy) { age += delta }
        } label: {
            Image(systemName: symbol)
                .font(.title3.bold())
                .frame(width: 48, height: 48)
                .background(Setup.lime, in: Circle())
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
                            .fill(Setup.ink.opacity(year.isMultiple(of: 5) ? 0.55 : 0.2))
                            .frame(width: 2, height: year.isMultiple(of: 5) ? 30 : 16)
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
                Capsule().fill(Setup.green).frame(width: 5, height: 42).allowsHitTesting(false)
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
