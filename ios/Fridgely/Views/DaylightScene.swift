import SwiftUI

struct Daylight {
    let hour: Int
    let onboardingMascot: ImageResource
    let checkinMascot: ImageResource
    let sky: Color
    let horizon: Color
    let ridge: Color
    let hill: Color

    var night: Bool { !(6...18).contains(hour) }
    var sunPosition: CGFloat { night ? 0.85 : CGFloat(hour - 6) / 12 }

    init(hour: Int) {
        self.hour = hour
        switch hour {
        case 6...9:
            onboardingMascot = .fridgeMorning
            checkinMascot = .fridgeRise
            sky = Color(hex: 0x73CBFF)
            horizon = Color(hex: 0xEAF8FF)
            ridge = Color(hex: 0x629CFA)
            hill = Color(hex: 0xAE96FF)
        case 10...15:
            onboardingMascot = .fridgeNoon
            checkinMascot = .fridgeMidday
            sky = Color(hex: 0x84BCFF)
            horizon = Color(hex: 0xDFF2FF)
            ridge = Color(hex: 0xAB98F9)
            hill = Color(hex: 0x74ADFF)
        case 16...18:
            onboardingMascot = .fridgeEvening
            checkinMascot = .fridgeDusk
            sky = Color(hex: 0xAD88F8)
            horizon = Color(hex: 0xFF985C)
            ridge = Color(hex: 0x9E7AF2)
            hill = Color(hex: 0xF76183)
        default:
            onboardingMascot = .fridgeNight
            checkinMascot = .fridgeBedtime
            sky = Color(hex: 0x384993)
            horizon = Color(hex: 0xAD9CED)
            ridge = Color(hex: 0x9174ED)
            hill = Color(hex: 0x6F8ADA)
        }
    }
}

struct MascotBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct DaylightScene: View {
    enum Framing {
        case welcome, tour, onboarding, fridge, header, list

        var hasTextOverSky: Bool { self == .header || self == .list }

        // Place the horizon at the mascot's feet, or below the rows on denser screens.
        var horizon: CGFloat {
            switch self {
            case .welcome, .tour: 0.43
            case .onboarding, .fridge: 0.34
            case .header: 0.26
            case .list: 0.65
            }
        }
    }

    let hour: Int?
    var framing: Framing = .onboarding
    var mascot: CGRect?
    var intro = 5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.scenePhase) private var phase
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        if let hour {
            landscape(hour)
        } else {
            TimelineView(.everyMinute) { tick in
                landscape(localHour(tick.date))
            }
        }
    }

    private func localHour(_ date: Date) -> Int {
        var local = calendar
        local.timeZone = timeZone
        return local.component(.hour, from: date)
    }

    private func landscape(_ hour: Int) -> some View {
        let light = Daylight(hour: hour)
        let horizon = framing.horizon
        let creamHill = framing == .welcome || framing == .tour
        let illustrated = framing == .fridge || creamHill
        let canvas = illustrated ? Palette.ivory : Palette.canvas
        let nightSky = illustrated && light.night
        let sky: [Color] = if nightSky {
            [Palette.midnight, Palette.midnight, Palette.dusk, Color(hex: 0xA95E86)]
        } else if (16...18).contains(hour) {
            [light.sky, Color(hex: 0xFF8899), light.horizon, Color(hex: 0xFFE49A)]
        } else {
            [light.sky, illustrated ? Palette.ivory : light.horizon]
        }
        return ZStack {
            LinearGradient(
                colors: sky,
                startPoint: .top, endPoint: UnitPoint(x: 0.5, y: horizon + 0.06)
            )
            skyDetails(light)
                .opacity(intro >= 1 ? 1 : 0)
                .offset(y: intro >= 1 ? 0 : 32)
            GeometryReader { bounds in
                SkyMotion(hour: hour, paused: reduceMotion || phase != .active)
                    .frame(height: bounds.size.height * horizon)
            }
            Group {
                if let mascot {
                    let side = min(mascot.width, mascot.height)
                    // Match GroceryArt's shadow and the resting wheels of the skater.
                    let ground = mascot.midY + side * (framing == .welcome ? 0.4475 : 0.425)
                    GeometryReader { bounds in
                        let height = max(1, bounds.size.height)
                        Hills(horizon: (ground - side * 0.16) / height)
                            .fill(illustrated ? (light.night ? Palette.berry : Palette.watermelon) : light.ridge)
                        Group {
                            if creamHill {
                                // Warm cream so the headline and mascot lead, not the hill.
                                SkateHill(ground: ground, side: framing == .tour ? max(side, bounds.size.width * 0.74) : side).fill(Color(hex: 0xFFF0D4))
                            } else {
                                Meadow(ground: ground, side: side).fill(illustrated ? Palette.honey : light.hill)
                            }
                        }
                        .offset(y: intro >= 2 ? 0 : 48)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.53).delay(0.09), value: intro >= 2)
                        if !creamHill {
                            LinearGradient(colors: [.clear, canvas.opacity(illustrated ? 1 : 0.96)],
                                           startPoint: UnitPoint(x: 0.5, y: ground / height),
                                           endPoint: UnitPoint(x: 0.5, y: (ground + 55) / height))
                        }
                    }
                    .clipped()
                } else {
                    Hills(horizon: horizon)
                        .fill(light.ridge)
                    Hills(horizon: horizon + 0.04)
                        .fill(light.hill)
                        .scaleEffect(x: -1, y: 1)
                }
            }
            .offset(y: intro >= 2 ? 0 : 80)
            .opacity(intro >= 2 ? 1 : 0)
            // Quiet the sky behind the navigation bar, and the hills behind the copy.
            LinearGradient(stops: [
                .init(color: canvas.opacity(nightSky ? 0 : 0.62), location: 0),
                .init(color: canvas.opacity(0), location: 0.16),
                .init(color: canvas.opacity(0), location: mascot == nil ? horizon - 0.01 : 0.16),
                .init(color: canvas.opacity(mascot == nil ? 0.97 : 0), location: horizon + 0.12),
                .init(color: canvas.opacity(mascot == nil ? 0.84 : 0), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            if framing.hasTextOverSky {
                canvas.opacity(light.night ? 0.64 : 0.46)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: hour)
        .ignoresSafeArea(.container)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func skyDetails(_ light: Daylight) -> some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let progress = light.sunPosition
            let level = framing.horizon
            // Keep the welcome sun above the skater rather than behind the board.
            let sunLevel = framing == .welcome ? 0.184 : level - (framing == .fridge && light.night ? 0.13 : 0.05)
            let glow = Color(hex: light.night ? 0xFFF2BF : 0xFFDA3E)
            let highlight = light.night ? glow : Color.white
            let size = min(width * 0.21, height * 0.115)
            let orbit = framing == .welcome ? min(0.70, 0.14 + progress * 0.72) : 0.14 + progress * 0.72
            Image(light.night ? .iconMoon : .iconSun)
                .resizable()
                .frame(width: size, height: size)
                .foregroundStyle(glow)
                .shadow(color: glow.opacity(0.85), radius: 24)
                .position(x: width * orbit,
                          y: height * (sunLevel - sin(progress * .pi) * (framing == .welcome ? 0.075 : 0.12)))
            Image(light.night ? .iconStars : .iconCloud)
                .resizable()
                .frame(width: light.night ? 28 : 56, height: light.night ? 28 : 56)
                .foregroundStyle(highlight)
                .opacity(framing.hasTextOverSky ? 0.24 : 0.85)
                .position(x: width * 0.1, y: height * level * 0.62)
            Image(light.night ? .iconStars : .iconCloud)
                .resizable()
                .frame(width: light.night ? 18 : 40, height: light.night ? 18 : 40)
                .foregroundStyle(highlight)
                .opacity(framing.hasTextOverSky ? 0.2 : 0.75)
                .position(x: width * 0.88, y: height * level * 0.53)
        }
    }
}

// One continuous dome. The skater samples this same curve at both wheels.
struct SkateHill: Shape {
    let ground: CGFloat
    let side: CGFloat

    // Wheel contacts in the 400-point Sprig artwork, relative to its center.
    nonisolated static let wheelCenter: CGFloat = -5.5 / 400
    nonisolated static let wheelHalfSpan: CGFloat = 76.5 / 400

    nonisolated static func drop(_ x: CGFloat, side: CGFloat) -> CGFloat {
        let offset = x - side * wheelCenter
        let half = side * wheelHalfSpan
        // A gentle rise rather than a tall dome, so the hill reads as ground.
        return 0.28 * (offset * offset - half * half) / max(side, 1)
    }

    func path(in rect: CGRect) -> Path {
        let left = ground + Self.drop(-rect.midX, side: side)
        let right = ground + Self.drop(rect.midX, side: side)
        let middle = ground + Self.drop(0, side: side)
        // A quadratic Bézier at t = 0.5 weights its three points 1:2:1.
        let control = 2 * middle - (left + right) / 2
        return Path { path in
            path.move(to: CGPoint(x: 0, y: left))
            path.addQuadCurve(to: CGPoint(x: rect.width, y: right),
                              control: CGPoint(x: rect.midX, y: control))
            path.addLine(to: CGPoint(x: rect.width, y: rect.height))
            path.addLine(to: CGPoint(x: 0, y: rect.height))
            path.closeSubpath()
        }
    }
}

// A shallow crest leaves room for the full stance, including the widest poses.
private struct Meadow: Shape {
    let ground: CGFloat
    let side: CGFloat

    func path(in rect: CGRect) -> Path {
        let top = ground - side * 0.095
        let edge = ground + side * 0.08
        return Path { path in
            path.move(to: CGPoint(x: 0, y: edge))
            path.addCurve(to: CGPoint(x: rect.width, y: edge),
                          control1: CGPoint(x: rect.width * 0.22, y: top - side * 0.06),
                          control2: CGPoint(x: rect.width * 0.78, y: top - side * 0.06))
            path.addLine(to: CGPoint(x: rect.width, y: rect.height))
            path.addLine(to: CGPoint(x: 0, y: rect.height))
            path.closeSubpath()
        }
    }
}

private struct Hills: Shape {
    var horizon: CGFloat

    var animatableData: CGFloat {
        get { horizon }
        set { horizon = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let y = h * horizon
        return Path { path in
            path.move(to: CGPoint(x: 0, y: y + h * 0.04))
            path.addCurve(
                to: CGPoint(x: w, y: y - h * 0.03),
                control1: CGPoint(x: w * 0.44, y: y + h * 0.09),
                control2: CGPoint(x: w * 0.63, y: y - h * 0.08)
            )
            path.addLine(to: CGPoint(x: w, y: h))
            path.addLine(to: CGPoint(x: 0, y: h))
            path.closeSubpath()
        }
    }
}

// The birds, clouds and stars are Core Animation loops. The render server moves them, so the
// sky behind every page no longer wakes the app to redraw a canvas for each frame.
private struct SkyMotion: UIViewRepresentable {
    let hour: Int
    let paused: Bool

    func makeUIView(context: Context) -> SkyMotionView { SkyMotionView() }

    func updateUIView(_ view: SkyMotionView, context: Context) {
        view.show(hour: hour, paused: paused)
    }
}

private final class SkyMotionView: UIView {
    private enum Scene { case morning, evening, day, night }
    private var scene: Scene?
    private var paused = true
    private var built: (scene: Scene, paused: Bool, size: CGSize)?

    // A white cut-out of the cloud, like the template-rendered drawing it replaces.
    private static let cloud: CGImage? = {
        let rect = CGRect(x: 0, y: 0, width: 70, height: 70)
        return UIGraphicsImageRenderer(size: rect.size).image { context in
            UIImage(resource: .iconCloud).draw(in: rect)
            UIColor.white.setFill()
            context.fill(rect, blendMode: .sourceIn)
        }.cgImage
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("Programmatic view") }

    func show(hour: Int, paused: Bool) {
        scene = switch hour {
        case 6...9: .morning
        case 16...18: .evening
        case 10...15: .day
        default: .night
        }
        self.paused = paused
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let scene, bounds.width > 0, bounds.height > 0 else { return }
        if let built, built.scene == scene, built.paused == paused, built.size == bounds.size { return }
        built = (scene, paused, bounds.size)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.sublayers?.forEach { $0.removeFromSuperlayer() }
        // Reduce Motion and inactive scenes hold the same still frame as before.
        let time = paused ? 4 : Date.timeIntervalSinceReferenceDate
        switch scene {
        case .morning, .evening: addFlock(evening: scene == .evening, time: time)
        case .day: addClouds(time: time)
        case .night: addStars(time: time)
        }
        CATransaction.commit()
    }

    /// Repeats `value` over one period, starting where the clock is now, so every page's sky agrees.
    private func loop(_ target: CALayer, _ keyPath: String, period: Double, time: Double, steps: Int,
                      value: (Double) -> Any) {
        let phase = time.truncatingRemainder(dividingBy: period)
        guard !paused else {
            target.setValue(value(phase), forKeyPath: keyPath)
            return
        }
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = (0...steps).map { value(period * Double($0) / Double(steps)) }
        animation.keyTimes = (0...steps).map { NSNumber(value: Double($0) / Double(steps)) }
        animation.calculationMode = .linear
        animation.duration = period
        animation.timeOffset = phase
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        // Smoother than the 20 fps canvas, while letting the display slow down.
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        target.add(animation, forKey: keyPath)
    }

    private func addFlock(evening: Bool, time: Double) {
        let width = bounds.width
        let altitude = bounds.height * (evening ? 0.53 : 0.42)
        let color = UIColor(Color(hex: evening ? 0x563667 : 0x33649B)).cgColor
        let flock = CALayer()
        flock.frame = bounds
        layer.addSublayer(flock)
        // Morning birds fly left and evening birds right, crossing every 15 seconds.
        loop(flock, "transform.translation.x", period: 15, time: time, steps: 1) { t in
            (evening ? 1 : -1) * (t / 15 * (width + 132) - 20)
        }
        for i in 0..<(evening ? 5 : 3) {
            let index = Double(i)
            let span = 12 - index
            let bird = CALayer()
            bird.position = CGPoint(x: evening ? -21 * index : width + 21 * index,
                                    y: altitude + (i.isMultiple(of: 2) ? index * 6 : -index * 5))
            flock.addSublayer(bird)
            loop(bird, "transform.translation.y", period: 2 * .pi / 0.8, time: time, steps: 32) { t in
                7 * sin(t * 0.8 - index)
            }
            let wings = CAShapeLayer()
            wings.fillColor = nil
            wings.strokeColor = color
            wings.lineWidth = 1.9
            wings.lineCap = .round
            wings.lineJoin = .round
            bird.addSublayer(wings)
            loop(wings, "path", period: 2 * .pi / 10, time: time, steps: 16) { t in
                Self.bird(span: span, wing: span * (0.22 + 0.42 * sin(t * 10 + index * 2)))
            }
        }
    }

    private static func bird(span: Double, wing: Double) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -span, y: -wing))
        path.addQuadCurve(to: .zero, control: CGPoint(x: -span * 0.4, y: -5))
        path.addQuadCurve(to: CGPoint(x: span, y: -wing), control: CGPoint(x: span * 0.4, y: -5))
        return path
    }

    private func addClouds(time: Double) {
        let width = bounds.width
        for i in 0..<3 {
            let cloud = CALayer()
            cloud.contents = Self.cloud
            cloud.bounds = CGRect(x: 0, y: 0, width: 70, height: 70)
            cloud.opacity = 0.55
            cloud.position = CGPoint(x: -50, y: bounds.height * (0.36 + Double(i) * 0.18))
            layer.addSublayer(cloud)
            // Each cloud drifts across in 54 seconds, a third of a lap apart.
            loop(cloud, "position.x", period: 54, time: time + Double(i) * 18, steps: 1) { t in
                t / 54 * (width + 100) - 50
            }
        }
    }

    private func addStars(time: Double) {
        for i in 0..<26 {
            let radius = i.isMultiple(of: 4) ? 2.4 : 1.3
            let star = CALayer()
            star.bounds = CGRect(x: 0, y: 0, width: 2 * radius, height: 2 * radius)
            star.cornerRadius = radius
            star.backgroundColor = UIColor.white.cgColor
            star.position = CGPoint(x: bounds.width * Double((i * 37 + 5) % 100) / 100,
                                    y: bounds.height * Double(15 + (i * 29) % 68) / 100)
            layer.addSublayer(star)
            loop(star, "opacity", period: 2 * .pi / 1.6, time: time, steps: 24) { t in
                Float(0.72 + 0.28 * sin(t * 1.6 + Double(i)))
            }
        }
    }
}
