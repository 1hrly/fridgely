import SwiftUI

extension Gender {
    var mascot: ImageResource {
        switch self {
        case .female: .fridgeRibbon
        case .male: .fridgeCap
        case .nonBinary: .fridgeBeats
        case .undisclosed: .fridgeIncognito
        }
    }
}

struct FridgeMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let image: ImageResource
    var enteringFrom: Edge?

    private var swap: AnyTransition {
        guard !reduceMotion else { return .identity }
        let arrival = enteringFrom.map { AnyTransition.move(edge: $0) } ?? .scale(scale: 0.86, anchor: .bottom)
        return .asymmetric(
            insertion: arrival.combined(with: .opacity),
            removal: .scale(scale: 0.85).combined(with: .opacity).animation(.easeOut(duration: 0.16))
        )
    }

    var body: some View {
        ZStack {
            Image(image)
                .resizable()
                .scaledToFit()
                .id(image)
                .transition(swap)
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.52, bounce: 0.18), value: image)
        .accessibilityHidden(true)
    }
}
