import SwiftUI

struct GroceryArt: View {
    let mascot: ImageResource
    var enteringFrom: Edge?

    var body: some View {
        GeometryReader { proxy in
            let h = min(proxy.size.height, proxy.size.width)
            ZStack {
                Ellipse()
                    .fill(Setup.ink.opacity(0.09))
                    .frame(width: h * 0.63, height: h * 0.055)
                    .offset(y: h * 0.425)
                FridgeMark(image: mascot, enteringFrom: enteringFrom, looping: true)
                    .frame(width: h, height: h)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .allowsHitTesting(false)
    }
}
