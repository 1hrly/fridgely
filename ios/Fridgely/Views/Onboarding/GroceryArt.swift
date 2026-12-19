import SwiftUI

struct GroceryArt: View {
    let mascot: ImageResource
    var enteringFrom: Edge?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var floating = false

    var body: some View {
        GeometryReader { proxy in
            let welcome = mascot == .fridgeWelcome
            let h = min(proxy.size.height, proxy.size.width / (welcome ? 1.46 : 1))
            ZStack {
                Ellipse()
                    .fill(Setup.ink.opacity(welcome ? 0.2 : 0.09))
                    .frame(width: h * (welcome ? 1.12 : 0.64), height: h * 0.085)
                    .offset(y: h * 0.42)
                FridgeMark(image: mascot, enteringFrom: enteringFrom)
                    .frame(width: h, height: h)
                    .shadow(color: Setup.ink.opacity(0.14), radius: 0, y: h * 0.016)
                    .offset(y: floating ? -h * 0.025 : 0)
                if welcome {
                    sticker(.berry, height: h * 0.38, tilt: -14)
                        .offset(x: -h * 0.43, y: h * 0.27)
                    sticker(.clementine, height: h * 0.34, tilt: 12)
                        .offset(x: h * 0.52, y: h * 0.25)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .onChange(of: reduceMotion, initial: true) {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                floating = !reduceMotion
            }
        }
    }

    private func sticker(_ image: ImageResource, height: CGFloat, tilt: Double) -> some View {
        Image(image)
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .rotationEffect(.degrees(tilt))
            .shadow(color: Setup.ink.opacity(0.15), radius: 0, y: height * 0.025)
    }
}
