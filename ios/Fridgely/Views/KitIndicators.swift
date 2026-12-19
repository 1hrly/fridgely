import SwiftUI

// Native counterparts of Apps SDK UI's Indicator and ShimmerText components.
// Keep animation local to the glyph/text, not the containing list or transcript.
struct KitLoadingIndicator: View {
    var size: CGFloat = 20
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Rectangle()
            .frame(width: size, height: size)
            .mask {
                ZStack(alignment: .top) {
                    Circle().strokeBorder(AngularGradient(colors: [.clear, .black], center: .center,
                                                          startAngle: .degrees(-90), endAngle: .degrees(270)), lineWidth: 2)
                    Circle().frame(width: 2, height: 2)
                }
            }
            .keyframeAnimator(initialValue: 0.0, repeating: !reduceMotion) { ring, degrees in
                ring.rotationEffect(.degrees(degrees))
            } keyframes: { _ in
                MoveKeyframe(0)
                LinearKeyframe(360, duration: 0.8)
            }
            .accessibilityHidden(true)
    }
}

private struct KitLoadingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let still = reduceMotion
        HStack(spacing: 4) {
            ForEach(0..<3) { index in
                Circle().frame(width: 8, height: 8)
                    .keyframeAnimator(initialValue: 0.0, repeating: !reduceMotion) { dot, time in
                        let phase = (time + 1 - 0.2 * Double(index)).truncatingRemainder(dividingBy: 1)
                        let pulse = phase < 0.2 ? phase / 0.2 : (1 - phase) / 0.8
                        dot.opacity(still ? 0.4 : 0.15 + 0.25 * pulse)
                    } keyframes: { _ in
                        MoveKeyframe(0)
                        LinearKeyframe(1, duration: 1)
                    }
            }
        }
        .frame(height: 24)
        .accessibilityHidden(true)
    }
}

private struct KitShimmerText: View {
    let label: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var ready = false

    var body: some View {
        if !ready || reduceMotion || contrast == .increased {
            Text(label).task(id: reduceMotion || contrast == .increased) {
                guard !ready, !reduceMotion, contrast == .standard else { return }
                do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
                ready = true
            }
        } else {
            let colors = [Palette.ink, KitToken.gray200, Palette.ink]
            Text(label).keyframeAnimator(initialValue: CGFloat(-0.5), repeating: true) { text, x in
                text.foregroundStyle(LinearGradient(
                    colors: colors,
                    startPoint: UnitPoint(x: x, y: 0), endPoint: UnitPoint(x: x + 0.5, y: 0)
                ))
            } keyframes: { _ in
                MoveKeyframe(-0.5)
                CubicKeyframe(1.25, duration: 2.1)
                LinearKeyframe(1.25, duration: 0.9)
            }
        }
    }
}

struct KitLoading: View {
    enum Kind { case activity, reply, generation }
    let label: String
    var kind: Kind = .activity

    var body: some View {
        HStack(spacing: DS.itemSpacing) {
            switch kind {
            case .activity:
                KitLoadingIndicator()
                Text(label)
            case .reply:
                KitShimmerText(label: label)
                KitLoadingDots()
            case .generation:
                KitShimmerText(label: label)
            }
        }
        .font(FridgeType.label)
        .foregroundStyle(Palette.ink)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .task(id: label) {
            // Avoid announcing work that has already finished.
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            AccessibilityNotification.Announcement(label).post()
        }
    }
}

struct KitCircularProgress: View {
    let value: Double
    let total: Double
    var color: Color = Palette.violetFill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fraction = total > 0 ? min(max(value / total, 0), 1) : 0
        ZStack {
            Circle().stroke(color.opacity(0.14), lineWidth: 2.8)
            Circle().trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: fraction)
        }
        .padding(2.8)
        .frame(width: 28, height: 28)
        .accessibilityRepresentation { ProgressView(value: fraction) }
    }
}
