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
        .foregroundStyle(Color(hex: 0x053D38)) // Sprig’s outline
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

private struct BubbleTone {
    let top: Color   // lit upper face
    let face: Color  // lower face
    let side: Color  // extruded edge and tinted shadow
    let ink: Color

    // Pale faces and soft inks keep the bubbles quieter than the headline.
    static let violet = BubbleTone(top: Color(hex: 0xFCFAFF), face: Color(hex: 0xEFE8FF), side: Color(hex: 0xD6C8F6), ink: Color(hex: 0x8B6CC8))
    static let cherry = BubbleTone(top: Color(hex: 0xFFFAFA), face: Color(hex: 0xFFE8EA), side: Color(hex: 0xF3C3C9), ink: Color(hex: 0xC4545F))
    static let blue = BubbleTone(top: Color(hex: 0xF9FCFF), face: Color(hex: 0xE6F1FF), side: Color(hex: 0xBCD4F3), ink: Color(hex: 0x4F7EBB))
    static let white = BubbleTone(top: .white, face: Color(hex: 0xFDFBF7), side: Color(hex: 0xEDE3D3), ink: Color(hex: 0x5E7A75))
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

private struct BubbleBody: View {
    let tone: BubbleTone
    let tail: CGFloat
    let trailing: Bool
    let depth: CGFloat

    var body: some View {
        let shape = ChatBubbleShape(tail: tail, trailing: trailing)
        GeometryReader { box in
            let height = box.size.height - tail
            ZStack(alignment: .topLeading) {
                // A darker copy underneath gives the bubble its thickness.
                shape.fill(tone.side).offset(y: depth)
                shape.fill(LinearGradient(colors: [tone.top, tone.face], startPoint: .top, endPoint: .bottom))
                // Gloss along the upper edge, lit from the top left.
                Capsule()
                    .fill(LinearGradient(colors: [.white.opacity(0.9), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom))
                    .frame(width: box.size.width * 0.4, height: height * 0.2)
                    .offset(x: height * 0.42, y: height * 0.12)
                shape.stroke(LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 1)
            }
            .compositingGroup()
            .shadow(color: tone.side.opacity(0.3), radius: depth * 1.5, y: depth * 1.1)
        }
    }
}

/// A rounded bubble with a short tail curling down from a lower corner.
private struct ChatBubbleShape: Shape {
    let tail: CGFloat
    let trailing: Bool

    func path(in rect: CGRect) -> Path {
        let body = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(1, rect.height - tail))
        let radius = body.height * 0.46
        var hook = Path()
        hook.move(to: CGPoint(x: body.minX + radius * 0.4, y: body.maxY - radius * 0.6))
        hook.addLine(to: CGPoint(x: body.minX + radius * 1.6, y: body.maxY - 1))
        hook.addQuadCurve(to: CGPoint(x: body.minX + radius * 0.15, y: rect.maxY),
                          control: CGPoint(x: body.minX + radius, y: body.maxY + tail * 0.55))
        hook.addQuadCurve(to: CGPoint(x: body.minX + radius * 0.4, y: body.maxY - radius * 0.6),
                          control: CGPoint(x: body.minX + radius * 0.45, y: body.maxY + tail * 0.1))
        hook.closeSubpath()
        let bubble = Path(roundedRect: body, cornerRadius: radius, style: .continuous).union(hook)
        guard trailing else { return bubble }
        return bubble.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: rect.minX + rect.maxX, ty: 0))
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
