import SwiftUI

struct KitchenQuestion<Controls: View>: View {
    let title: String
    let message: String
    let mascot: ImageResource
    @ViewBuilder var controls: Controls

    var body: some View {
        OnboardingPage(title: title, message: message, artHeight: 126) {
            GroceryArt(mascot: mascot)
        } accessory: {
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
