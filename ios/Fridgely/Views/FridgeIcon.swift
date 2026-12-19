import SwiftUI

struct FridgeIcon: View {
    let image: ImageResource
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @State private var displayed: ImageResource?

    init(_ image: ImageResource, size: CGFloat = 22) {
        self.image = image
        self.size = size
    }

    var body: some View {
        let art = Image(image)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
        let motion = Motion(image)
        let forward: CGFloat = direction == .rightToLeft ? -1 : 1
        let oriented = art.flipsForRightToLeftLayoutDirection(motion.directional)
        if reduceMotion {
            oriented
        } else {
            // Animate once per illustration, not on every keystroke or list update.
            oriented.keyframeAnimator(initialValue: CGFloat.zero, trigger: displayed) { view, beat in
                view
                    .scaleEffect(1 + beat * motion.zoom)
                    .rotationEffect(.degrees(Double(beat) * motion.tilt), anchor: motion.pivot)
                    .offset(x: beat * motion.dx * size * forward, y: beat * motion.dy * size)
            } keyframes: { _ in
                CubicKeyframe(1, duration: 0.16)
                CubicKeyframe(-0.32, duration: 0.15)
                CubicKeyframe(0, duration: 0.21)
            }
            .onChange(of: image, initial: true) { displayed = image }
        }
    }

    private struct Motion {
        var zoom: CGFloat = 0
        var tilt: Double = 0
        var pivot: UnitPoint = .center
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        var directional = false

        init(_ image: ImageResource) {
            switch image {
            case .iconBell, .iconBellOff, .iconClock:
                pivot = .top
                tilt = -15
            case .iconReplay, .iconRefresh, .iconSoon:
                tilt = image == .iconReplay ? -26 : 26
            case .iconHaptics:
                tilt = -11
                dx = 0.05
            case .iconNext, .iconChevron, .iconBack, .iconUndo, .iconSuggest:
                directional = true
                dx = image == .iconNext || image == .iconChevron ? 0.12 : -0.12
                dy = image == .iconSuggest ? -0.1 : 0
            case .iconSend:
                directional = true
                dx = 0.08
                dy = -0.08
            case .iconDone, .iconCheck, .iconAdd, .iconPlus, .iconMinus, .iconCamera, .iconChat:
                zoom = 0.13
            case .iconMore, .iconClose, .iconUnchecked:
                zoom = 0.05
            default:
                pivot = .bottom
                tilt = -6
                dy = -0.065
            }
        }
    }
}

extension Label where Title == Text, Icon == FridgeIcon {
    @MainActor
    init(_ title: LocalizedStringKey, fridgeIcon image: ImageResource, size: CGFloat = 22) {
        self.init { Text(title) } icon: { FridgeIcon(image, size: size) }
    }
}
