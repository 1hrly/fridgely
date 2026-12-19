import Lottie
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
    var looping = false

    // The catalog supplies the stills. Lottie loads its JSON by bundle name.
    private static let clips: [ImageResource: String] = [
        .fridgeWelcome: "FridgeWelcome",
        .fridgeCamera: "FridgeCamera",
        .fridgeChef: "FridgeChef",
        .fridgePancakes: "FridgePancakes",
        .fridgePencil: "FridgePencil",
        .fridgeAutograph: "FridgeAutograph",
        .fridgeBirthday: "FridgeBirthday",
        .fridgeHug: "FridgeHug",
        .fridgeRibbon: "FridgeRibbon",
        .fridgeCap: "FridgeCap",
        .fridgeBeats: "FridgeBeats",
        .fridgeIncognito: "FridgeIncognito",
        .fridgeMorning: "FridgeMorning",
        .fridgeNoon: "FridgeNoon",
        .fridgeEvening: "FridgeEvening",
        .fridgeNight: "FridgeNight",
        .fridgeBell: "FridgeBell",
        .fridgeChampion: "FridgeChampion",
        .fridgeBasket: "FridgeBasket",
        .fridgeFresh: "FridgeFresh",
        .fridgeSoon: "FridgeSoon",
        .fridgeCalendar: "FridgeCalendar",
        .fridgeScout: "FridgeScout",
        .fridgeAssistant: "FridgeAssistant",
    ]

    @ViewBuilder private var artwork: some View {
        if !reduceMotion, let name = Self.clips[image], let clip = LottieAnimation.named(name) {
            LottieView(animation: clip)
                .resizable()
                .playing(loopMode: looping ? .loop : .playOnce)
                .aspectRatio(1, contentMode: .fit)
        } else {
            Image(image).resizable().scaledToFit()
        }
    }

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
            artwork
                .id(image)
                .transition(swap)
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.46, bounce: 0.12), value: image)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
