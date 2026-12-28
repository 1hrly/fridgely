import SwiftUI

struct GroceryArt: View {
    let mascot: ImageResource
    var introduction: TourIntro.Phase? = nil

    var body: some View {
        GeometryReader { proxy in
            let h = min(proxy.size.height, proxy.size.width)
            ZStack {
                Ellipse()
                    .fill(Palette.ink.opacity(0.07))
                    .blur(radius: h * 0.018)
                    .frame(width: h * 0.63, height: h * 0.055)
                    .offset(y: h * 0.425)
                FridgeMark(image: mascot, grounded: true, looping: true,
                           introduction: introduction)
                    .frame(width: h, height: h)
                    .anchorPreference(key: MascotBounds.self, value: .bounds) { $0 }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .allowsHitTesting(false)
    }
}
