import Lottie
import SwiftUI

// The hill and lettering stay fixed. Only the rider's layer tree moves during a pan.
struct SkateTrack: UIViewRepresentable {
    let side: CGFloat
    let stage: Int
    let flip: () -> Void

    func makeUIView(context: Context) -> TrackView { TrackView(frame: .zero) }

    func updateUIView(_ view: TrackView, context: Context) {
        view.flip = flip
        view.configure(side: side, stage: stage)
    }

    static func dismantleUIView(_ view: TrackView, coordinator: ()) {
        view.stop()
    }
}

final class TrackView: UIView, UIGestureRecognizerDelegate {
    private let rider = UIView()
    private let art = LottieAnimationView(animation: LottieAnimation.named("FridgeWelcome"))
    private let wind = CALayer()
    private let hubs = [CALayer(), CALayer()]
    private var side: CGFloat = 0
    private var stage = 0
    private var distance: CGFloat = 0
    private var clock: CADisplayLink?
    private var glide: (from: CGFloat, to: CGFloat, start: Double, duration: Double)?
    private var lastWind = 0.0
    private var intensity: Float = 0
    var flip: (() -> Void)?

    // Place the leading wheel near the edge. Banking carries the torso farther
    // out so about half the mascot disappears beyond either side of the phone.
    private var limit: CGFloat { max(0, bounds.midX - side * 0.205) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(rider)
        rider.layer.addSublayer(wind)
        rider.addSubview(art)
        art.contentMode = .scaleAspectFit
        art.loopMode = .loop
        art.backgroundBehavior = .pauseAndRestore
        for hub in hubs {
            hub.backgroundColor = UIColor(Color(hex: 0x52BE98)).cgColor
            let dot = CALayer()
            dot.backgroundColor = UIColor.white.cgColor
            hub.addSublayer(dot)
            rider.layer.addSublayer(hub)
        }
        wind.opacity = 0
        for i in 0..<5 {
            let line = CAShapeLayer()
            line.fillColor = nil
            line.strokeColor = UIColor(i == 1 ? Palette.honey : Color.white).cgColor
            line.lineCap = .round
            wind.addSublayer(line)
        }
        let pan = UIPanGestureRecognizer(target: self, action: #selector(drag(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        addGestureRecognizer(pan)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.require(toFail: pan)
        addGestureRecognizer(tap)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = "Make the skater flip"
        accessibilityHint = "Drag left or right to ride along the hill."
        accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "Ride left") { [weak self] _ in self?.coast(to: -1); return true },
            UIAccessibilityCustomAction(name: "Ride right") { [weak self] _ in self?.coast(to: 1); return true }
        ]
        #if IPHONE_PREVIEW
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-welcomeCheck") && args.contains("-uiTesting") {
            NotificationCenter.default.addObserver(self, selector: #selector(check(_:)), name: InteractionCheck.press, object: nil)
        }
        #endif
    }

    required init?(coder: NSCoder) { fatalError("Programmatic view") }

    func configure(side: CGFloat, stage: Int) {
        if self.side != side { self.side = side; setNeedsLayout() }
        guard self.stage != stage else { return }
        let previous = self.stage
        self.stage = stage
        rider.isHidden = stage < 3
        if stage == 3 {
            layoutIfNeeded()
            distance = -(bounds.width / 2 + side)
            place(distance)
            animate(to: 0, duration: 1.08)
        } else if stage >= 4 && previous < 3 {
            place(0)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stop(); art.pause() }
        else { art.play() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard side > 0 else { return }
        let u = side / 400
        rider.isHidden = stage < 3
        rider.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        rider.layer.anchorPoint = CGPoint(x: 194.5 / 400, y: 379.0 / 400)
        art.frame = rider.bounds
        for (hub, x) in zip(hubs, [CGFloat(118), 271]) {
            hub.bounds = CGRect(x: 0, y: 0, width: 14*u, height: 14*u)
            hub.position = CGPoint(x: x*u, y: 366*u)
            hub.cornerRadius = 7*u
            hub.sublayers?.first?.frame = CGRect(x: 9*u, y: 4.5*u, width: 5*u, height: 5*u)
            hub.sublayers?.first?.cornerRadius = 2.5*u
        }
        wind.position = CGPoint(x: side / 2, y: 0)
        for (i, layer) in (wind.sublayers ?? []).enumerated() {
            guard let line = layer as? CAShapeLayer else { continue }
            let y = CGFloat([127, 160, 225, 280, 340][i]) * u
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 145*u, y: y))
            path.addQuadCurve(to: CGPoint(x: (i.isMultiple(of: 2) ? 242 : 210)*u, y: y - 8*u),
                              controlPoint: CGPoint(x: 180*u, y: y + (i.isMultiple(of: 2) ? 10 : -10)*u))
            line.path = path.cgPath
            line.lineWidth = 4*u
        }
        place(distance)
    }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let pan = gesture as? UIPanGestureRecognizer else { return true }
        let v = pan.velocity(in: self)
        return abs(v.x) > abs(v.y)
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        other.view is UIScrollView
    }

    override func accessibilityActivate() -> Bool { tapped(); return true }
    @objc private func tapped() { flip?() }

    @objc private func drag(_ pan: UIPanGestureRecognizer) {
        switch pan.state {
        case .began:
            glide = nil
            fallthrough
        case .changed:
            // Consume each delta even at a stop so reversing never has a dead zone.
            let delta = pan.translation(in: self).x
            move(to: distance + delta, speed: pan.velocity(in: self).x)
            pan.setTranslation(.zero, in: self)
        default:
            animate(to: 0, duration: 0.52)
        }
    }

    private func move(to x: CGFloat, speed: CGFloat) {
        let next = min(limit, max(-limit, x))
        guard next != distance else { return }
        lastWind = CACurrentMediaTime()
        intensity = Float(min(0.85, abs(speed) / 460))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wind.opacity = intensity
        let direction: CGFloat = next > distance ? -1 : 1
        let shift = (abs(next).truncatingRemainder(dividingBy: 36) - 18) * 0.6
        wind.setAffineTransform(CGAffineTransform(scaleX: direction, y: 1).translatedBy(x: shift, y: 0))
        CATransaction.commit()
        place(next)
        startClock()
    }

    private func place(_ x: CGFloat) {
        guard side > 0 else { return }
        distance = x
        let u = side / 400
        let midpoint = x - 5.5*u
        let half = 76.5*u
        // Solve for the two contacts on the same parabola as the backdrop.
        // The projected wheelbase shortens on steeper sections.
        var dx = half
        var angle: CGFloat = 0
        var drop: CGFloat = 0
        for _ in 0..<4 {
            let left = SkateHill.drop(midpoint - dx, side: side)
            let right = SkateHill.drop(midpoint + dx, side: side)
            angle = atan2(right - left, 2*dx)
            drop = (left + right) / 2
            dx = half * cos(angle)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rider.layer.position = CGPoint(x: bounds.midX + midpoint, y: bounds.midY + 179*u + drop)
        rider.layer.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        for hub in hubs { hub.setAffineTransform(CGAffineTransform(rotationAngle: x / (13*u))) }
        CATransaction.commit()
    }

    private func coast(to direction: CGFloat) {
        animate(to: direction * limit, duration: 0.42)
    }

    private func animate(to target: CGFloat, duration: Double) {
        glide = (distance, target, CACurrentMediaTime(), duration)
        startClock()
    }

    private func startClock() {
        guard clock == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        clock = link
    }

    func stop() {
        clock?.invalidate()
        clock = nil
        glide = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.targetTimestamp
        #if IPHONE_PREVIEW
        if let start = sweepStart {
            let t = min(1, max(0, (now - start) / 0.65))
            move(to: limit * (2*t - 1), speed: 2*limit / 0.65)
            samples.append((now, distance))
            if t >= 1 { sweepStart = nil }
        }
        #endif
        if let motion = glide {
            let t = min(1, max(0, (now - motion.start) / motion.duration))
            let progress = motion.duration > 1 ? 1 - pow(1-t, 4) : t*t*(3-2*t)
            let x = motion.from + (motion.to - motion.from) * progress
            if motion.duration > 1 { place(x) }
            else { move(to: x, speed: (x - distance) / max(0.001, now - link.timestamp)) }
            if t >= 1 {
                glide = nil
                if motion.to != 0 { animate(to: 0, duration: 0.52) }
            }
        }
        let fade = min(1, max(0, (now - lastWind - 0.05) / 0.15))
        if fade > 0 {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            wind.opacity = intensity * Float(1 - fade)
            CATransaction.commit()
        }
        if glide == nil && fade >= 1 { stop() }
    }

    #if IPHONE_PREVIEW
    private var sweepStart: Double?
    private var samples: [(Double, CGFloat)] = []

    @objc private func check(_ note: Notification) {
        switch note.object as? String {
        case "Left": move(to: -limit, speed: -360)
        case "Right":
            samples.removeAll()
            sweepStart = CACurrentMediaTime()
            startClock()
        case "Release":
            sweepStart = nil
            if let folder = note.userInfo?["folder"] as? URL {
                let rows = samples.map { "\($0.0),\($0.1)" }.joined(separator: "\n")
                try? rows.write(to: folder.appending(path: "Skate.csv"), atomically: true, encoding: .utf8)
            }
            animate(to: 0, duration: 0.52)
        default: break
        }
    }
    #endif
}
