import SwiftUI
import UserNotifications

struct CookSteps: View {
    let recipe: RecipeSuggestion
    let available: [FridgeItem]
    let back: () -> Void
    let finish: () -> Void
    let errorMessage: String?
    let warnAllergens: Bool
    @State private var step = 0
    @State private var minutes = 5
    @State private var name = ""
    @State private var timers: [CookingTimer] = []
    @State private var elapsed = Set<UUID>()
    @State private var alerts = false
    @StateObject private var voice = CookingVoice()
    @State private var live = CookActivity()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                instructions
                    .padding(DS.screenPadding)
            }
            .onChange(of: step) {
                reader.scrollTo("instruction", anchor: .top)
            }
        }
        .fridgeActionBar {
            FittingRow {
                Button("Previous", action: previous).buttonStyle(KitButtonStyle(variant: .ghost)).disabled(step == 0)
                if step + 1 < recipe.steps.count {
                    Button(action: next) {
                        Text("Next step").frame(maxWidth: .infinity)
                    }.buttonStyle(KitButtonStyle())
                } else {
                    Button(action: finish) {
                        Text("I cooked this").frame(maxWidth: .infinity)
                    }.buttonStyle(KitButtonStyle())
                        .accessibilityIdentifier("finishCookMode")
                }
            }
        }
        .onAppear {
            live.start(title: recipe.title, state: activityState, finish: finish)
            alerts = NotificationManager.shared.authorized
        }
        .onChange(of: activityState) { _, state in live.update(state) }
        .onChange(of: phase) { _, phase in
            if phase == .background { voice.stop() }
        }
        .onDisappear {
            voice.stop()
            live.end()
            timers.forEach(removeAlert)
        }
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: DS.itemSpacing) {
            Button("Back to ingredients", action: back).buttonStyle(KitButtonStyle(variant: .ghost))
            Text(recipe.title).fridgeHeading(FridgeType.heading)
            if !portions.isEmpty { Text(portions).font(FridgeType.detail).foregroundStyle(Palette.muted) }
            if warnAllergens {
                KitAlert(message: "Check labels and cross-contact risks. Recipe suggestions can't verify allergens.", tone: .warning)
            }
            SwipeCard(left: "Next", right: "Back", onLeft: next, onRight: previous) {
                VStack(alignment: .leading, spacing: DS.itemSpacing) {
                    HStack {
                        KitCircularProgress(value: Double(step + 1), total: Double(recipe.steps.count)).accessibilityHidden(true)
                        Text("Step \(step + 1) of \(recipe.steps.count)").font(FridgeType.label)
                    }
                    Text(recipe.steps[step]).fridgeHeading(FridgeType.heading)
                        .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
                }.padding(DS.screenPadding).softSurface()
            }.id("instruction")
            if let errorMessage { KitAlert(message: errorMessage) }
            if step + 1 == recipe.steps.count {
                Text("Mark as cooked to subtract these amounts. You can undo it here.").font(FridgeType.detail)
            }
            timerControls
            Button {
                if voice.enabled { voice.stop() }
                else { Task { await voice.start(step: recipe.steps[step], perform: respond) } }
            } label: {
                Label(voice.enabled ? "Stop listening" : "Hands-free cooking", fridgeIcon: .kitChat)
            }
            .buttonStyle(KitButtonStyle(variant: .soft, tone: .discovery))
            if !voice.status.isEmpty { Text(voice.status).font(FridgeType.label).foregroundStyle(Palette.blue) }
            Text("Try \"Next step\", \"Repeat step\", \"Start a 6 minute timer for onions\" or \"Swap spinach\".")
                .font(FridgeType.detail).foregroundStyle(Palette.muted)
            Text("From your fridge").cardCaption()
            ForEach(recipe.ingredients, id: \.index) { ingredient in
                GroceryLine {
                    Text(ingredient.name)
                } amount: {
                    Text("\(ingredient.quantity.formatted()) \(ingredient.unit)")
                }.font(FridgeType.detail)
            }
            if let pantry = recipe.pantry, !pantry.isEmpty { Text("Pantry: \(pantry.joined(separator: ", "))") }
        }
    }

    private var portions: String {
        recipe.ingredients.map {
            [$0.quantity.formatted(), $0.unit, $0.name].filter { !$0.isEmpty }.joined(separator: " ")
        }.joined(separator: ", ")
    }

    private var activityState: CookingAttributes.ContentState {
        .init(step: step + 1, total: recipe.steps.count, instruction: recipe.steps[step],
              timers: timers.filter { !elapsed.contains($0.id) })
    }

    private var timerControls: some View {
        VStack(alignment: .leading, spacing: DS.itemSpacing) {
            ForEach(timers) { timer in
                HStack {
                    VStack(alignment: .leading) {
                        Text(timer.name).font(FridgeType.label)
                        if elapsed.contains(timer.id) {
                            Label("Time's up", fridgeIcon: .kitBell)
                        } else {
                            Text(timerInterval: timer.started...timer.end, countsDown: true)
                                .font(FridgeType.heading.monospacedDigit())
                        }
                    }
                    if elapsed.contains(timer.id) {
                        Button("Dismiss") { cancel(timer) }.buttonStyle(KitButtonStyle(variant: .ghost))
                    } else {
                        Button("Cancel") { cancel(timer) }.buttonStyle(KitButtonStyle(variant: .ghost)).accessibilityLabel("Cancel \(timer.name) timer")
                    }
                }
                .task(id: timer.id) {
                    try? await Task.sleep(for: .seconds(max(0, timer.end.timeIntervalSinceNow)))
                    if !Task.isCancelled, elapsed.insert(timer.id).inserted { Haptics.notify(.success) }
                }
            }
            if timers.count - elapsed.count < 3 {
                TextField("Timer name, e.g. onions", text: $name).kitInput()
                KitStepper("Timer · \(minutes) min", value: $minutes, in: 1...180)
            }
            FittingRow {
                if timers.count - elapsed.count < 3 {
                    Button("Start timer") { _ = start(name, seconds: minutes * 60); name = "" }
                        .buttonStyle(KitButtonStyle())
                        .accessibilityIdentifier("startCookTimer")
                }
                if !alerts {
                    Button("Enable timer alerts") {
                        Task {
                            alerts = await NotificationManager.shared.requestAuthorization()
                            if alerts { timers.forEach(schedule) }
                        }
                    }.buttonStyle(KitButtonStyle(variant: .soft))
                }
            }
            Text(alerts ? "Timers alert while locked. Leaving Cook mode cancels them." :
                    "No background alerts. Leaving Cook mode cancels timers.")
                .font(FridgeType.detail).foregroundStyle(Palette.muted)
        }.card()
    }

    private func start(_ label: String, seconds: Int) -> String {
        timers.removeAll { elapsed.contains($0.id) }
        elapsed.removeAll()
        guard timers.count < 3 else { return "Cancel a timer before starting another." }
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? "Step \(step + 1)" : String(trimmed.prefix(36))
        let timer = CookingTimer(name: title, seconds: seconds)
        timers.append(timer)
        timers.sort { $0.end < $1.end }
        schedule(timer)
        Haptics.confirm()
        return "\(title) timer started for \(seconds / 60) minutes and \(seconds % 60) seconds."
    }

    private func schedule(_ timer: CookingTimer) {
        guard alerts, timer.end > .now, !ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return }
        let content = UNMutableNotificationContent()
        content.title = "Time's up"
        content.body = timer.name
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, timer.end.timeIntervalSinceNow), repeats: false)
        let request = UNNotificationRequest(identifier: timer.id.uuidString, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    private func removeAlert(_ timer: CookingTimer) {
        guard !ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [timer.id.uuidString])
    }

    private func cancel(_ timer: CookingTimer) {
        removeAlert(timer)
        elapsed.remove(timer.id)
        timers.removeAll { $0.id == timer.id }
        Haptics.tick()
    }

    private func respond(_ command: CookingCommand) -> String {
        switch command {
        case .next: next()
        case .previous: previous()
        case .repeatStep: break
        case let .timer(seconds, name): return start(name, seconds: seconds)
        case let .cancel(name):
            let matches = timers.filter { name.isEmpty || $0.name.foodKey == name.foodKey }
            guard matches.count == 1, let timer = matches.first else { return "Please specify one timer by name." }
            cancel(timer)
            return "\(timer.name) cancelled."
        case let .swap(food):
            guard recipe.ingredients.contains(where: { $0.name.foodKey == food.foodKey }) else {
                return "Please name a fridge ingredient in this recipe."
            }
            let groups = FoodGroup.allCases.filter { $0 != .economical && $0.matches(food) }
            let choices = available.filter { item in
                item.available && !recipe.ingredients.contains { $0.name.foodKey == item.name.foodKey } &&
                    groups.contains { $0.matches(item.name) }
            }.prefix(3).map(\.name)
            guard !choices.isEmpty else { return "I don't see a similar item in your fridge." }
            return "You have \(choices.joined(separator: ", ")). Return to ingredients to remix before cooking. Nothing changed."
        case .stop: return ""
        }
        return "Step \(step + 1). \(recipe.steps[step])"
    }

    private func previous() { step = max(0, step - 1); Haptics.tick() }
    private func next() { step = min(recipe.steps.count - 1, step + 1); Haptics.tick() }
}
