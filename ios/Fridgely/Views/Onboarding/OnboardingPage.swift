import SwiftUI

struct OnboardingPage<Artwork: View, Accessory: View>: View {
    let title: String
    let message: String
    var artHeight: CGFloat = 205
    @ViewBuilder var artwork: Artwork
    @ViewBuilder var accessory: Accessory

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 590
            ScrollView {
                VStack(spacing: compact ? 14 : 26) {
                    artwork
                        .frame(height: min(artHeight, proxy.size.width * 0.72, max(64, proxy.size.height * (compact ? 0.23 : 0.33))))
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
                .padding(.horizontal, DS.screenPadding)
                .padding(.vertical, compact ? 10 : 20)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
    }
}
