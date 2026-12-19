import Lottie
import SwiftUI

private struct WelcomeSkater: View {
    let animation: LottieAnimation
    @State private var flipping = false

    var body: some View {
        Button {
            flipping = true
        } label: {
            LottieView(animation: animation)
                .playbackMode(.playing(.marker(flipping ? "Flip" : "idle", loopMode: flipping ? .playOnce : .loop)))
                .animationDidFinish { finished in
                    if finished { flipping = false }
                }
                .frame(width: 240, height: 240)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Make the skater flip")
    }
}

struct OnboardingPage<Accessory: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let symbol: String
    let showsSkater: Bool
    let title: String
    let message: String
    @ViewBuilder var accessory: Accessory

    init(symbol: String, showsSkater: Bool = false, title: String, message: String, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        self.symbol = symbol
        self.showsSkater = showsSkater
        self.title = title
        self.message = message
        self.accessory = accessory()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if showsSkater, !reduceMotion, let animation = LottieAnimation.named("WelcomeSkater") {
                    WelcomeSkater(animation: animation)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 52))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 120, height: 120)
                        .background(Color.accentColor.opacity(0.15), in: Circle())
                        .padding(.bottom, 8)
                }
                Text(title)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                accessory
                    .padding(.top, 8)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical, alignment: .center)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }
}
