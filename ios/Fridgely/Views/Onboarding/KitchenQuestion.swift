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

// Reuse the prompt bubble for replies. Narrow screens and large reader
// poses don't leave enough space for text beside the character.
struct KitchenReply: PreferenceKey {
    static var defaultValue: String? { nil }

    static func reduce(value: inout String?, nextValue: () -> String?) {
        value = nextValue() ?? value
    }
}

struct KitchenArt: View {
    enum Scene { case portions, food, cooking, done }

    let kitchen: Kitchen
    let scene: Scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reaction: Reaction?

    private struct Reaction: Identifiable {
        let id = UUID()
        let pose: ImageResource
        let line: String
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
            .preference(key: KitchenReply.self, value: reaction?.line)
            .onChange(of: kitchen) { previous, current in
                if previous.people != current.people {
                    respond(pose(for: .portions), "Table for \(current.people)!")
                } else if previous.goal != current.goal {
                    respond(.fridgeGoal, current.goal.rawValue)
                } else if previous.diet != current.diet {
                    respond(pose(for: .food), current.diet == .any ? "Open menu!" : current.diet.rawValue)
                } else if previous.avoid.count != current.avoid.count {
                    respond(.fridgeAvoid, current.avoid.isEmpty ? "List clear!" : "\(current.avoid.count) to avoid")
                } else if previous.confident != current.confident {
                    respond(pose(for: .cooking), current.confident ? "Yes, chef!" : "Step by step!")
                } else if let tool = current.equipment.symmetricDifference(previous.equipment).first {
                    let added = current.equipment.contains(tool)
                    respond(added ? .fridgeEquip : .fridgeStow, added ? "\(tool.rawValue)!" : "No \(tool.rawValue.lowercased())")
                }
            }
            .task(id: reaction?.id) {
                guard reaction != nil else { return }
                do { try await Task.sleep(for: .seconds(1.6)) } catch { return }
                reaction = nil
            }
    }

    private func respond(_ pose: ImageResource, _ line: String) {
        reaction = Reaction(pose: scene == .done ? .fridgeReviewed : pose, line: line)
    }
}
