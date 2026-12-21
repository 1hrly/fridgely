import SwiftUI

/// Welcome headline: "Use every [food] / [food] before it / goes bad. [food]".
/// Three library illustrations sit between and after the words, each in a
/// round chip that swaps to the next grocery on its own staggered beat.
/// Soft 3D greeting bubbles float behind the edges of the headline.
struct WelcomeLettering: View {
    let visible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 56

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
        let chip = size * 1.08
        let gap = size * 0.2
        let running = visible && !reduceMotion
        return VStack(spacing: size * 0.04) {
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
                CyclingGrocery(foods: CyclingGrocery.fruit, side: chip, delay: 1.6, running: running)
            }
        }
        // The scaled metric above already accounts for Dynamic Type.
        .font(.custom("PlusJakartaSans-Medium", fixedSize: size))
        .tracking(-size * 0.04)
        .foregroundStyle(TourType.ink)
        .lineLimit(1)
        .fixedSize()
        // Bubbles are positioned against the headline, so they shrink with it.
        .background {
            GeometryReader { box in
                ForEach(Greeting.all) { greeting in
                    GreetingBubble(greeting: greeting, font: size * greeting.scale, visible: visible,
                                   floating: running && phase == .active)
                        .position(x: box.size.width * greeting.x, y: box.size.height * greeting.y)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// A greeting placed around the headline, in fractions of the headline's size.
private struct Greeting: Identifiable {
    let word: String
    let tone: BubbleTone
    let x: CGFloat
    let y: CGFloat
    let scale: CGFloat
    let tilt: Double
    let trailingTail: Bool
    let delay: Double
    var id: String { word }

    // Above the first line, beside the second and under the third, so every
    // bubble peeks out from behind the headline without covering its words.
    static let all = [
        Greeting(word: "Welcome!", tone: .violet, x: 0.15, y: -0.08, scale: 0.27, tilt: -6, trailingTail: false, delay: 0),
        Greeting(word: "Hi!", tone: .cherry, x: 1.01, y: 0.43, scale: 0.25, tilt: 8, trailingTail: true, delay: 0.15),
        Greeting(word: "Hola", tone: .blue, x: 0.06, y: 1.08, scale: 0.25, tilt: 5, trailingTail: false, delay: 0.3),
        Greeting(word: "Namaste", tone: .white, x: 0.7, y: 1.1, scale: 0.25, tilt: -5, trailingTail: true, delay: 0.45),
    ]
}

/// One chat bubble with thickness, a lit face, a glossy highlight and a soft
/// float. Reduce Motion and inactive scenes keep it still.
private struct GreetingBubble: View {
    let greeting: Greeting
    let font: CGFloat
    let visible: Bool
    let floating: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lifted = false

    var body: some View {
        let tail = font * 0.34
        Text(greeting.word)
            .font(.custom("PlusJakartaSans-Medium", fixedSize: font))
            .tracking(-font * 0.01)
            .foregroundStyle(greeting.tone.ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, font * 0.75)
            .padding(.vertical, font * 0.45)
            .padding(.bottom, tail)
            .background {
                // Depth comes from layers, not a perspective transform, which
                // stalled app-window captures on the iPhone.
                BubbleBody(tone: greeting.tone, tail: tail, trailing: greeting.trailingTail, depth: font * 0.2)
            }
            .rotationEffect(.degrees(greeting.tilt + (lifted ? 1.5 : -1.5)))
            .offset(y: lifted ? -font * 0.2 : font * 0.2)
            .scaleEffect(visible || reduceMotion ? 1 : 0.55)
            .opacity(visible ? 1 : 0)
            .animation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.4).delay(0.35 + greeting.delay), value: visible)
            .task(id: floating) {
                guard floating else {
                    withAnimation(.easeOut(duration: 0.3)) { lifted = false }
                    return
                }
                try? await Task.sleep(for: .seconds(0.9 + greeting.delay))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 2.4 + greeting.delay).repeatForever(autoreverses: true)) {
                    lifted = true
                }
            }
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
