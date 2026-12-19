import SwiftData
import SwiftUI

struct QuickSetupView: View {
    var replay = false
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var choiceWidth: CGFloat = 114
    @State private var step = 1
    @State private var kitchen = Kitchen()
    @State private var customized = false
    @State private var fullTour = false
    @State private var failed = false

    var body: some View {
        if fullTour {
            OnboardingView(replay: replay)
        } else {
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    if step > 1 {
                        Button {
                            customized = false
                            step -= 1
                        } label: { FridgeIcon(.iconBack) }
                        .accessibilityLabel("Back")
                        .setupIconButton()
                    }
                    Text("Fridgely").fridgeHeading(FridgeType.heading, color: .accentColor)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityLabel("Welcome to Fridgely")
                    Spacer()
                    Text("\(step) / 3").font(FridgeType.label.monospacedDigit())
                        .fixedSize()
                    if replay {
                        Button { dismiss() } label: { FridgeIcon(.iconClose) }
                            .setupIconButton().accessibilityLabel("Close preview")
                    }
                }
                .padding(.horizontal, 16).frame(minHeight: 52)
                Group {
                    switch step {
                    case 1: household
                    case 2: diet
                    default: tools
                    }
                }
                .id(step)
                .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if step == 1 {
                    Button("Take the full tour instead") { fullTour = true }
                        .font(FridgeType.detail).frame(minHeight: 44).padding(.bottom, 12)
                } else if customized {
                    Button {
                        if step == 2 { advance() } else { finish(kitchen.equipment) }
                    } label: {
                        Text(step == 2 ? "Continue" : "Finish setup").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryActionStyle())
                    .disabled(step == 2 && !kitchen.avoid.validFoodList)
                    .padding(.horizontal, 20).padding(.vertical, 12)
                    .background(.regularMaterial)
                }
            }
            .foregroundStyle(Palette.ink)
            .fridgeBackground(hour: [7, 10, 16][step - 1], framing: step == 1 ? .welcome : .onboarding)
            .alert("Couldn't save your kitchen. Please try again.", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private var household: some View {
        OnboardingPage(title: "Who are you cooking for?", message: "I'll match meals and shopping ideas to your household.", artHeight: 280) {
            FridgeMark(image: .fridgeWelcome, looping: true)
        } accessory: {
            grid {
                ForEach(1...5, id: \.self) { size in
                    choice(size == 1 ? "Just me" : "\(size) people") {
                        kitchen.people = size
                        advance()
                    }
                }
                Menu {
                    ForEach(6...24, id: \.self) { size in
                        Button("\(size) people") { kitchen.people = size; advance() }
                    }
                } label: { Text("6 or more").choiceLabel(selected: false) }
            }
        }
    }

    private var diet: some View {
        OnboardingPage(title: "What matters at mealtime?", message: "Pick one to start, or combine a goal with foods to avoid.", artHeight: 148) {
            FridgeMark(image: .fridgeBasket)
        } accessory: {
            if customized {
                VStack(spacing: 12) {
                    Picker("Goal", selection: $kitchen.goal) {
                        ForEach(KitchenGoal.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    Picker("Diet", selection: $kitchen.diet) {
                        ForEach(Diet.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    FoodListField(title: "Allergies or exclusions", values: $kitchen.avoid)
                }.card()
            } else {
                grid {
                    ForEach(KitchenGoal.allCases, id: \.self) { goal in
                        choice(goal.rawValue) { kitchen.goal = goal; advance() }
                    }
                    ForEach([Diet.vegetarian, .vegan], id: \.self) { diet in
                        choice(diet.rawValue) { kitchen.diet = diet; advance() }
                    }
                }
                Button("Allergies or multiple preferences") { customized = true }
                    .font(FridgeType.label).frame(minHeight: 44)
            }
        }
    }

    private var tools: some View {
        OnboardingPage(title: "What's in your kitchen?", message: "Choose your setup. You can change it anytime in Profile.", artHeight: 160) {
            FridgeMark(image: .fridgeChef)
        } accessory: {
            if customized {
                grid {
                    ForEach(Appliance.allCases, id: \.self) { tool in
                        choice(tool.rawValue, selected: kitchen.equipment.contains(tool)) {
                            if !kitchen.equipment.insert(tool).inserted { kitchen.equipment.remove(tool) }
                        }
                    }
                }
            } else {
                VStack(spacing: 9) {
                    choice("Stovetop only") { finish([.stovetop]) }
                    choice("Stovetop & oven") { finish([.stovetop, .oven]) }
                    choice("Microwave only") { finish([.microwave]) }
                    choice("No appliances") { finish([]) }
                    choice("Choose my own") { kitchen.equipment = []; customized = true }
                }.card()
            }
        }
    }

    private func grid(@ViewBuilder content: () -> some View) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: max(114, choiceWidth)), spacing: 12)],
                  spacing: 10, content: content)
            .padding(20)
            .softSurface()
    }

    private func choice(_ title: String, selected: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).choiceLabel(selected: selected) }
            .buttonStyle(SetupPressStyle()).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func advance() {
        Haptics.tap()
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) {
            customized = false
            step += 1
        }
    }

    private func finish(_ equipment: Set<Appliance>) {
        guard !replay else { dismiss(); return }
        kitchen.equipment = equipment
        kitchen.smartTiming = true
        let profile = UserProfile(name: "", age: 0, gender: .undisclosed, checkinHour: 18)
        profile.remindersEnabled = false
        profile.kitchen = kitchen
        context.insert(profile)
        do {
            try context.save()
            Haptics.notify(.success)
        } catch {
            context.delete(profile)
            failed = true
        }
    }
}
