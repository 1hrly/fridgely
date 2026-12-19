import SwiftUI

struct SetupPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.965 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: configuration.isPressed)
    }
}

extension View {
    func setupIconButton() -> some View {
        labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .font(.body)
            .foregroundStyle(Palette.ink)
            .frame(width: 44, height: 44)
            .background(Palette.surface.opacity(0.75), in: Circle())
            .contentShape(Circle())
    }
}

struct OnboardingPage<Artwork: View, Accessory: View>: View {
    let title: String
    let message: String
    var artHeight: CGFloat = 205
    @ViewBuilder var artwork: Artwork
    @ViewBuilder var accessory: Accessory

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 420
            ScrollView {
                VStack(spacing: compact ? 14 : 26) {
                    artwork
                        .frame(height: min(artHeight, max(64, proxy.size.height * (compact ? 0.23 : 0.33))))
                        .accessibilityHidden(true)
                    VStack(spacing: 10) {
                        Text(title)
                            .fridgeHeading()
                            .accessibilityAddTraits(.isHeader)
                        Text(message)
                            .font(FridgeType.body)
                            .foregroundStyle(Palette.muted)
                            .lineSpacing(4)
                            .frame(maxWidth: 330)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    accessory
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, 24)
                .padding(.vertical, compact ? 10 : 20)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
    }
}
