import SwiftUI

struct KitchenQuestion<Controls: View>: View {
    let prompt: TourPrompt
    @ViewBuilder var controls: Controls

    var body: some View {
        OnboardingPage(prompt: prompt) {
            VStack(alignment: .leading, spacing: 6) {
                controls
            }
            .font(FridgeType.body)
            .tint(Palette.violetFill)
            .padding(DS.cardPadding)
            .softSurface()
        }
        .clipped()
    }
}
