import Lottie
import SwiftUI

extension Gender {
    var onboardingMascot: ImageResource {
        switch self {
        case .female: .fridgeRibbon
        case .male: .fridgeCap
        case .nonBinary: .fridgeBeats
        case .undisclosed: .fridgeIncognito
        }
    }

    var profileMascot: ImageResource {
        switch self {
        case .female: .fridgeBadgeRibbon
        case .male: .fridgeBadgeCap
        case .nonBinary: .fridgeBadgeBeats
        case .undisclosed: .fridgeBadgeShades
        }
    }
}

struct FridgeMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let image: ImageResource
    var grounded = false
    var looping = false
    var introduction: TourIntro.Phase?

    // The catalog supplies the stills. Lottie loads its JSON by bundle name.
    private static let clips: [ImageResource: String] = [
        .fridgeReadScan: "FridgeReadScan",
        .fridgeReadTrack: "FridgeReadTrack",
        .fridgeReadName: "FridgeReadName",
        .fridgeReadAge: "FridgeReadAge",
        .fridgeReadGender: "FridgeReadGender",
        .fridgeReadPortions: "FridgeReadPortions",
        .fridgeReadFood: "FridgeReadFood",
        .fridgeReadCooking: "FridgeReadCooking",
        .fridgeReadCheckin: "FridgeReadCheckin",
        .fridgeReadNotifications: "FridgeReadNotifications",
        .fridgeReadDone: "FridgeReadDone",
        .fridgeSolo: "FridgeSolo",
        .fridgeFeast: "FridgeFeast",
        .fridgeTomatoHug: "FridgeTomatoHug",
        .fridgeBroccoliHug: "FridgeBroccoliHug",
        .fridgeServings: "FridgeServings",
        .fridgeCarrotHug: "FridgeCarrotHug",
        .fridgeWhisk: "FridgeWhisk",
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
        .fridgeCatch: "FridgeCatch",
        .fridgeFresh: "FridgeFresh",
        .fridgeSoon: "FridgeSoon",
        .fridgeCalendar: "FridgeCalendar",
        .fridgeScout: "FridgeScout",
        .fridgeAssistant: "FridgeAssistant",
        .fridgeAlarm: "FridgeAlarm",
        .fridgeBadgeBeats: "FridgeBadgeBeats",
        .fridgeBadgeCap: "FridgeBadgeCap",
        .fridgeBadgeRibbon: "FridgeBadgeRibbon",
        .fridgeBadgeShades: "FridgeBadgeShades",
        .fridgeBedtime: "FridgeBedtime",
        .fridgeDeck: "FridgeDeck",
        .fridgeDusk: "FridgeDusk",
        .fridgeGuide: "FridgeGuide",
        .fridgeHousehold: "FridgeHousehold",
        .fridgeLabel: "FridgeLabel",
        .fridgeScanMiss: "FridgeScanMiss",
        .fridgeScanMatch: "FridgeScanMatch",
        .fridgeAim: "FridgeAim",
        .fridgeSteady: "FridgeSteady",
        .fridgeBrighten: "FridgeBrighten",
        .fridgeShelfScan: "FridgeShelfScan",
        .fridgeTally: "FridgeTally",
        .fridgeStoreCheck: "FridgeStoreCheck",
        .fridgeDiary: "FridgeDiary",
        .fridgeFavorites: "FridgeFavorites",
        .fridgePortion: "FridgePortion",
        .fridgeLens: "FridgeLens",
        .fridgeList: "FridgeList",
        .fridgeMidday: "FridgeMidday",
        .fridgePlate: "FridgePlate",
        .fridgePrivacy: "FridgePrivacy",
        .fridgePulse: "FridgePulse",
        .fridgeRise: "FridgeRise",
        .fridgeSettings: "FridgeSettings",
        .fridgeThinking: "FridgeThinking",
        .fridgeReviewed: "FridgeReviewed",
        .fridgeAllClear: "FridgeAllClear",
        .fridgeAvoid: "FridgeAvoid",
        .fridgeBerries: "FridgeBerries",
        .fridgeCompost: "FridgeCompost",
        .fridgeConnect: "FridgeConnect",
        .fridgeCutlery: "FridgeCutlery",
        .fridgeEmptyScan: "FridgeEmptyScan",
        .fridgeEnlarge: "FridgeEnlarge",
        .fridgeEquip: "FridgeEquip",
        .fridgeExample: "FridgeExample",
        .fridgeFind: "FridgeFind",
        .fridgeFinished: "FridgeFinished",
        .fridgeFirstItem: "FridgeFirstItem",
        .fridgeFrame: "FridgeFrame",
        .fridgeGallery: "FridgeGallery",
        .fridgeGather: "FridgeGather",
        .fridgeGoal: "FridgeGoal",
        .fridgeHalf: "FridgeHalf",
        .fridgeHello: "FridgeHello",
        .fridgeHungry: "FridgeHungry",
        .fridgeKeep: "FridgeKeep",
        .fridgeMarket: "FridgeMarket",
        .fridgeMenu: "FridgeMenu",
        .fridgeNoRush: "FridgeNoRush",
        .fridgeOne: "FridgeOne",
        .fridgeOpenShelf: "FridgeOpenShelf",
        .fridgeReadPhoto: "FridgeReadPhoto",
        .fridgeRemix: "FridgeRemix",
        .fridgeRepair: "FridgeRepair",
        .fridgeRetry: "FridgeRetry",
        .fridgeSeedling: "FridgeSeedling",
        .fridgeSend: "FridgeSend",
        .fridgeSimmer: "FridgeSimmer",
        .fridgeStocked: "FridgeStocked",
        .fridgeStow: "FridgeStow",
        .fridgeUncertain: "FridgeUncertain",
    ]

    private var playback: LottiePlaybackMode {
        switch introduction {
        case .reading?: .playing(.fromFrame(0, toFrame: 72, loopMode: .playOnce))
        case .speaking?: .playing(.fromFrame(72, toFrame: 168, loopMode: .loop))
        case .idle?: .paused(at: .frame(72))
        case nil: .playing(.fromProgress(nil, toProgress: 1, loopMode: looping ? .loop : .playOnce))
        }
    }

    @ViewBuilder private var artwork: some View {
        if !reduceMotion, let name = Self.clips[image], let clip = LottieAnimation.named(name) {
            LottieView(animation: clip)
                .resizable()
                .playbackMode(playback)
                .aspectRatio(1, contentMode: .fit)
        } else {
            Image(image).resizable().scaledToFit()
        }
    }

    private var swap: AnyTransition {
        guard !reduceMotion else { return .identity }
        if grounded { return .opacity }
        let arrival = AnyTransition.scale(scale: 0.86, anchor: .bottom)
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

// Each pull gets its own playback clock. Scrolling and navigation transitions
// can change the local Core Animation time of a newly attached layer.
struct BasketCatch: View {
    @State private var start = ContinuousClock.now

    var body: some View {
        TimelineView(.animation) { _ in
            let elapsed = start.duration(to: .now).components
            let seconds = Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
            BasketFrame(seconds: seconds)
        }
    }
}

private struct BasketFrame: UIViewRepresentable {
    let seconds: Double

    func makeUIView(context: Context) -> LottieAnimationView {
        let view = LottieAnimationView(animation: LottieAnimation.named("FridgeCatch"),
                                       configuration: LottieConfiguration(renderingEngine: .mainThread))
        view.contentMode = .scaleAspectFit
        return view
    }

    func updateUIView(_ view: LottieAnimationView, context: Context) {
        guard let animation = view.animation else { return }
        view.currentProgress = min(1, max(0, seconds / animation.duration))
    }
}
