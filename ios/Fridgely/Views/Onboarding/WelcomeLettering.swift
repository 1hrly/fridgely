import SwiftUI

struct WelcomeLettering: View {
    let visible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 52

    var body: some View {
        VStack(spacing: DS.small) {
            Text("Eat fresh.")
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0x154169), Color(hex: 0x007963)],
                                                startPoint: .leading, endPoint: .trailing))
            Text("Waste less.")
                .foregroundStyle(LinearGradient(colors: [Palette.berry, Color(hex: 0xC34017)],
                                                startPoint: .leading, endPoint: .trailing))
        }
        .font(.system(size: size, weight: .semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.3)
        .opacity(visible ? 1 : 0)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.85), value: visible)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Eat fresh. Waste less.")
        .accessibilityAddTraits(.isHeader)
    }
}
