import SwiftUI

nonisolated struct TourIntroduction: Sendable {
    let reader: ImageResource
    let phase: TourNarrator.Phase
    let answer: @MainActor @Sendable () -> Void
}

extension EnvironmentValues {
    @Entry var tourIntroduction: TourIntroduction?
}

struct GroceryArt: View {
    @Environment(\.tourIntroduction) private var intro
    let mascot: ImageResource

    var body: some View {
        GeometryReader { proxy in
            let h = min(proxy.size.height, proxy.size.width)
            ZStack {
                Ellipse()
                    .fill(Palette.ink.opacity(0.07))
                    .blur(radius: h * 0.018)
                    .frame(width: h * 0.63, height: h * 0.055)
                    .offset(y: h * 0.425)
                FridgeMark(image: intro?.reader ?? mascot, grounded: true, looping: true,
                           introduction: intro?.phase ?? .idle)
                    .frame(width: h, height: h)
                    .anchorPreference(key: MascotBounds.self, value: .bounds) { $0 }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .onChange(of: mascot) { intro?.answer() }
        .allowsHitTesting(false)
    }
}
