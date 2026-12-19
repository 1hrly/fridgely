import Lottie
import SwiftUI

struct OnboardingWelcomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flipping = false
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 48

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    hero
                        .frame(height: max(248, proxy.size.height * 0.57))
                    VStack(spacing: 18) {
                        VStack(spacing: -4) {
                            Text("Good food.")
                            Text("Less waste.")
                                .foregroundStyle(Setup.green)
                                .background(alignment: .bottom) {
                                    Capsule()
                                        .fill(Setup.lime)
                                        .frame(height: 12)
                                        .rotationEffect(.degrees(-2))
                                        .offset(y: -4)
                                }
                        }
                        .font(.system(size: titleSize, weight: .black, design: .rounded))
                        .tracking(-1.6)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        Text("See what's in your fridge and what to eat first, before it goes bad.")
                            .font(.title3.weight(.medium))
                            .foregroundStyle(Setup.muted)
                            .lineSpacing(3)
                            .frame(maxWidth: 340)
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 18)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height * 0.43)
                    .background(Setup.paper)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var hero: some View {
        VStack(spacing: 12) {
            Text("Fridgely")
                .font(.system(size: 29, weight: .black, design: .rounded))
                .tracking(-1)
                .foregroundStyle(.white)
                .accessibilityLabel("Welcome to Fridgely")
                .padding(.top, 10)
            Button {
                guard !reduceMotion, !flipping else { return }
                Haptics.tap()
                flipping = true
            } label: {
                if flipping, let animation = LottieAnimation.named("WelcomeSkater") {
                    LottieView(animation: animation)
                        .playbackMode(.playing(.marker("Flip", loopMode: .playOnce)))
                        .animationDidFinish { _ in flipping = false }
                } else {
                    GroceryArt(mascot: .fridgeWelcome)
                }
            }
            .buttonStyle(SetupPressStyle())
            .accessibilityLabel("Make the skater flip")
            .accessibilityHidden(reduceMotion)
            .frame(maxWidth: 440, maxHeight: .infinity)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) {
            Ellipse()
                .fill(Setup.paper)
                .frame(height: 128)
                .scaleEffect(x: 1.45, y: 1)
                .offset(y: 76)
        }
        .background {
            ZStack {
                LinearGradient(colors: [Setup.green, Color(hex: 0x21B889)], startPoint: .top, endPoint: .bottom)
                ForEach(0..<3) { ring in
                    Circle()
                        .stroke(.white.opacity(0.14), lineWidth: 1.5)
                        .scaleEffect(0.7 + Double(ring) * 0.32)
                        .offset(y: 48)
                }
            }
        }
        .clipped()
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .welcome)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
