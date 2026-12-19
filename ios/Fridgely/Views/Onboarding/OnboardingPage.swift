import SwiftUI

enum Setup {
    static let paper = Color(hex: 0xFFFCF3)
    static let sunshine = Color(hex: 0xFFEA9E)
    static let ink = Color(hex: 0x093F34)
    static let green = Color(hex: 0x007755)
    static let muted = Color(hex: 0x50685F)
    static let lime = Color(hex: 0xDEFA80)
}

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
            .font(.headline.bold())
            .foregroundStyle(Setup.ink)
            .frame(width: 44, height: 44)
            .background(.white.opacity(0.9), in: Circle())
            .contentShape(Circle())
    }

    func setupSurface(selected: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return background(.white, in: shape)
            .overlay { shape.strokeBorder(selected ? Setup.green : Setup.ink.opacity(0.1), lineWidth: selected ? 2 : 1) }
            .shadow(color: Setup.ink.opacity(0.06), radius: 0, y: 4)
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
                            .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                            .tracking(-0.8)
                            .accessibilityAddTraits(.isHeader)
                        Text(message)
                            .font(.body.weight(.medium))
                            .foregroundStyle(Setup.muted)
                            .lineSpacing(3)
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
