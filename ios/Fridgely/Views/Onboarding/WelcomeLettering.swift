import SwiftUI

/// Welcome headline: "Use every [food] / [food] before it / goes bad. [food]".
/// Three library illustrations sit between and after the words, each in a
/// round chip that swaps to the next grocery on its own staggered beat.
struct WelcomeLettering: View {
    let visible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 48

    var body: some View {
        // Shrink text and chips together on narrow phones and large text sizes.
        ViewThatFits(in: .horizontal) {
            ForEach([1.0, 0.85, 0.72, 0.6, 0.5], id: \.self) { scale in
                headline(size * scale)
            }
        }
        .opacity(visible ? 1 : 0)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.85), value: visible)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Use every grocery before it goes bad.")
        .accessibilityAddTraits(.isHeader)
    }

    private func headline(_ size: CGFloat) -> some View {
        let chip = size * 1.15
        let gap = size * 0.2
        let running = visible && !reduceMotion
        return VStack(spacing: size * 0.08) {
            HStack(spacing: gap) {
                Text("Use every")
                CyclingGrocery(foods: CyclingGrocery.produce, side: chip, delay: 0, running: running)
            }
            HStack(spacing: gap) {
                CyclingGrocery(foods: CyclingGrocery.dairy, side: chip, delay: 0.8, running: running)
                Text("before it")
            }
            HStack(spacing: gap) {
                Text("goes bad.")
                    .foregroundStyle(LinearGradient(colors: [Palette.watermelon, Color(hex: 0xF58A1F)],
                                                    startPoint: .leading, endPoint: .trailing))
                CyclingGrocery(foods: CyclingGrocery.fruit, side: chip, delay: 1.6, running: running)
            }
        }
        .font(.system(size: size, weight: .heavy, design: .rounded))
        .tracking(-size * 0.01)
        .foregroundStyle(LinearGradient(colors: [Color(hex: 0x3A1D5C), Color(hex: 0x6B2E86)],
                                        startPoint: .leading, endPoint: .trailing))
        .lineLimit(1)
        .fixedSize()
    }
}

/// A round chip that swaps grocery artwork with a soft scale, rise and fade.
private struct CyclingGrocery: View {
    static let produce: [ImageResource] = [.iconCarrot, .iconBroccoli, .iconTomato, .iconPepper, .iconAvocado, .iconCorn]
    static let dairy: [ImageResource] = [.iconEggs, .iconMilk, .iconCheese, .iconYogurt, .iconBread, .iconFish]
    static let fruit: [ImageResource] = [.iconStrawberry, .iconBanana, .iconLemon, .iconGrapes, .iconApple, .iconWatermelon]

    let foods: [ImageResource]
    let side: CGFloat
    let delay: Double
    let running: Bool
    @State private var index = 0

    var body: some View {
        ZStack {
            Circle()
                .fill(Palette.surface)
                .shadow(color: Palette.ink.opacity(0.08), radius: side * 0.08, y: side * 0.04)
            Image(foods[index])
                .resizable()
                .scaledToFit()
                .padding(side * 0.17)
                .id(index)
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.4).combined(with: .opacity).combined(with: .offset(y: side * 0.25)),
                    removal: .scale(scale: 1.3).combined(with: .opacity).combined(with: .offset(y: -side * 0.25))))
                .clipShape(Circle())
        }
        .frame(width: side, height: side)
        .task(id: running) {
            guard running else { return }
            try? await Task.sleep(for: .seconds(delay))
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.4))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(duration: 0.6, bounce: 0.25)) {
                    index = (index + 1) % foods.count
                }
            }
        }
    }
}
