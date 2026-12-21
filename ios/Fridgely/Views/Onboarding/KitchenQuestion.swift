import SwiftUI

struct KitchenQuestion<Controls: View>: View {
    let kitchen: Kitchen
    let scene: KitchenArt.Scene
    @ViewBuilder var controls: Controls

    private var prompt: TourPrompt {
        switch scene {
        case .portions: .portions
        case .food: .food
        case .cooking: .cooking
        case .done: .done(replay: false)
        }
    }

    var body: some View {
        OnboardingPage(prompt: prompt) {
            KitchenArt(kitchen: kitchen, scene: scene)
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

struct KitchenArt: View {
    enum Scene { case portions, food, cooking, done }

    let kitchen: Kitchen
    let scene: Scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var intro: TourIntro
    @State private var reaction: Reaction?

    private struct Reaction: Identifiable {
        let id = UUID()
        let pose: ImageResource
    }

    private func pose(for scene: Scene) -> ImageResource {
        switch scene {
        case .portions:
            switch kitchen.people {
            case 1: .fridgeSolo
            case 2: .fridgeServings
            default: .fridgeFeast
            }
        case .food:
            switch kitchen.diet {
            case .any: .fridgeCarrotHug
            case .vegetarian: .fridgeTomatoHug
            case .vegan: .fridgeBroccoliHug
            }
        case .cooking: kitchen.confident ? .fridgeChef : .fridgeWhisk
        case .done: .fridgeChampion
        }
    }

    var body: some View {
        GroceryArt(mascot: reaction?.pose ?? pose(for: scene))
            .phaseAnimator([false, true], trigger: reaction?.id) { art, raised in
                art.scaleEffect(raised && reaction != nil && !reduceMotion ? 1.06 : 1, anchor: .bottom)
            } animation: { raised in
                raised ? .easeOut(duration: 0.13) : .spring(duration: 0.3)
            }
            .onChange(of: kitchen) { previous, current in
                if previous.people != current.people {
                    respond(pose(for: .portions))
                } else if previous.goal != current.goal {
                    respond(.fridgeGoal)
                } else if previous.diet != current.diet {
                    respond(pose(for: .food))
                } else if previous.avoid.count != current.avoid.count {
                    respond(.fridgeAvoid)
                } else if previous.confident != current.confident {
                    respond(pose(for: .cooking))
                } else if let tool = current.equipment.symmetricDifference(previous.equipment).first {
                    let added = current.equipment.contains(tool)
                    respond(added ? .fridgeEquip : .fridgeStow)
                }
            }
            .task(id: intro.reply?.id ?? reaction?.id) {
                guard reaction != nil, intro.reply == nil else { return }
                do { try await Task.sleep(for: .seconds(1.6)) } catch { return }
                reaction = nil
            }
    }

    private func respond(_ pose: ImageResource) {
        reaction = Reaction(pose: scene == .done ? .fridgeReviewed : pose)
    }
}
