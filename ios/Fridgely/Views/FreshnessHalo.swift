import SwiftUI

/// The soft glow behind Soon and Expired groceries. SwiftUI draws the blurred circle once and
/// Core Animation runs the expired pulse, so a shelf of expired food doesn't redraw every frame.
struct FreshnessHalo: UIViewRepresentable {
    let color: Color
    let size: CGFloat
    let pulsing: Bool

    // Room for the blur to fade out, which a frame of exactly `size` would cut off.
    fileprivate static let bleed: CGFloat = 20
    private struct Key: Hashable {
        let color: Color
        let size: CGFloat
        let scale: CGFloat
    }
    private static var images: [Key: CGImage] = [:]

    func makeUIView(context: Context) -> HaloView { HaloView() }

    func updateUIView(_ view: HaloView, context: Context) {
        view.show(Self.image(color: color, size: size, scale: context.environment.displayScale), pulsing: pulsing)
    }

    private static func image(color: Color, size: CGFloat, scale: CGFloat) -> CGImage? {
        let key = Key(color: color, size: size, scale: scale)
        if let image = images[key] { return image }
        let renderer = ImageRenderer(content: Circle().fill(color.opacity(0.32)).blur(radius: 6)
            .frame(width: size, height: size)
            .padding(bleed))
        renderer.scale = scale
        let image = renderer.cgImage
        images[key] = image
        return image
    }
}

final class HaloView: UIView {
    private let halo = CALayer()
    private var pulsing = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.addSublayer(halo)
        halo.setValue(0.95, forKeyPath: "transform.scale")
    }

    required init?(coder: NSCoder) { fatalError("Programmatic view") }

    func show(_ image: CGImage?, pulsing: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        halo.contents = image
        CATransaction.commit()
        if pulsing != self.pulsing {
            self.pulsing = pulsing
            restart()
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let bleed = FreshnessHalo.bleed
        halo.bounds = CGRect(x: 0, y: 0, width: bounds.width + 2 * bleed, height: bounds.height + 2 * bleed)
        halo.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
    }

    // The same 1.2 s ease-in-out breath between 95% and 118% that SwiftUI animated.
    private func restart() {
        halo.removeAnimation(forKey: "pulse")
        guard pulsing, window != nil else { return }
        let pulse = CABasicAnimation(keyPath: "transform.scale")
        pulse.fromValue = 0.95
        pulse.toValue = 1.18
        pulse.duration = 1.2
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        pulse.isRemovedOnCompletion = false
        halo.add(pulse, forKey: "pulse")
    }
}
