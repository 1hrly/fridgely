import AuthenticationServices
import SwiftData
import SwiftUI
import UIKit

struct AssistantView: View {
    enum Mode: String, Identifiable {
        case ask, scan, recipes, plate
        var id: String { rawValue }
    }

    let profile: UserProfile
    let mode: Mode
    var mood: Craving?
    var energy: CookingEnergy = .automatic
    var requiredIDs: Set<String> = []
    @State private var maxMinutes: Int?
    @State private var focus: String?
    @State private var swaps: [String: String] = [:]
    @State private var weather: String?
    @State private var recovery = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \FridgeItem.expiresAt) private var items: [FridgeItem]
    @State private var signedIn = !ProcessInfo.processInfo.arguments.contains("-uiTesting") && KeychainStore.get(APIClient.assistantKey) != nil
    @State private var photoOptions = false
    @State private var adding = false
    @State private var isWorking = false
    @State private var message = ""
    @State private var answer = ""
    @State private var output: (kind: String, text: String)?
    @State private var errorMessage: String?
    @State private var update: AssistantUpdate?
    @State private var recipes: [RecipeIdeasView.Option]?
    @State private var guiding = false
    @State private var plate: PlateEstimate?
    @State private var plateStock: [AssistantUpdate.Snapshot] = []
    @State private var thumbnail: Data?
    @State private var scanPreview: UIImage?
    @State private var skipped = Set<String>()
    @State private var saved = false
    @FocusState private var typing: Bool

    private var needsConsent: Bool {
        #if IPHONE_PREVIEW
        false
        #else
        profile.aiConsentVersion != AIConsent.version
        #endif
    }

    private var canUseAssistant: Bool {
        #if IPHONE_PREVIEW
        return mode == .recipes
        #else
        guard !needsConsent else { return false }
        #if DEBUG
        if mode == .scan, APIClient.scanFixture != nil { return true }
        if mode == .recipes, APIClient.recipeFixture != nil { return true }
        if mode == .plate, APIClient.plateFixture != nil { return true }
        #endif
        return signedIn
        #endif
    }

    var body: some View {
        NavigationStack {
            content
                .scrollDismissesKeyboard(.interactively)
                .fridgeBackground(hour: 15)
                .fridgeNavigationTitle(Text(needsConsent ? "AI processing" : mode == .recipes ? "Dinner Deck" : mode == .plate ? "Snap plate" : mode == .scan ? "Scan fridge" : "Ask Fridgely"))
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        if let recipe = recipes?.first?.recipe {
                            ReportMenu(recipe: recipe).id(recipe.key)
                        } else if let output {
                            ReportMenu(kind: output.kind, content: output.text)
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }.disabled(isWorking)
                    }
                }
                .interactiveDismissDisabled(isWorking)
                .sheet(isPresented: $adding) { ItemEditorView() }
                .task(id: canUseAssistant) {
                    guard canUseAssistant else { return }
                    if mode == .recipes, recipes == nil { await loadRecipes() }
                    #if DEBUG
                    if mode == .scan, APIClient.scanFixture != nil, update == nil,
                       let image = ImageCompressor.jpeg(from: UIImage(resource: .demoFridge)) {
                        await ask(photo: image)
                    }
                    if mode == .plate, APIClient.plateFixture != nil { await analyzePlate(Data()) }
                    #endif
                }
        }
    }

    private func captured(_ image: UIImage) {
        photoOptions = false
        guard let data = ImageCompressor.jpeg(from: image) else {
            errorMessage = "Couldn't read the photo. Please try again."
            return
        }
        if mode == .plate {
            thumbnail = ImageCompressor.jpeg(from: image, maxDimension: 420)
            plate = nil
            Task { await analyzePlate(data) }
        } else {
            Task { await ask(photo: data) }
        }
    }

    @ViewBuilder private var content: some View {
        if needsConsent {
            AIConsentView(profile: profile)
        } else if canUseAssistant, !isWorking, update == nil, let plate {
            PlateReview(plate: plate, original: plateStock, thumbnail: thumbnail, recentlyCooked: recentlyCooked,
                        confirm: logPlate, retake: { self.plate = nil; thumbnail = nil }, errorMessage: errorMessage)
        } else if guiding, let option = recipes?.first, update == nil {
            CookSteps(recipe: option.recipe, available: recipeStock, back: { guiding = false },
                      finish: { cook(option.batch) }, errorMessage: errorMessage, warnAllergens: !profile.kitchen.avoid.isEmpty)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !canUseAssistant {
                        signIn
                    } else if isWorking {
                        VStack(spacing: 8) {
                            FridgeMark(image: .fridgeScout, looping: true).frame(height: 110)
                            Text("Checking your fridge...")
                        }
                        .frame(maxWidth: .infinity)
                    } else if let update {
                        changes(update)
                    } else if mode == .plate || mode == .scan || photoOptions {
                        if !answer.isEmpty { Text(answer).textSelection(.enabled) }
                        ScanView(profile: profile, plate: mode == .plate, onCapture: captured)
                    } else if mode == .recipes {
                        #if !IPHONE_PREVIEW
                        remixControls
                        #endif
                        if let recipes {
                            RecipeIdeasView(options: recipes, profile: profile, mood: mood, weather: weather,
                                            recovery: recovery, cook: cook, skip: skip, start: startCooking,
                                            save: bookmark, swap: swap, available: recipeStock)
                        }
                        if errorMessage != nil || recipes?.isEmpty == true {
                            Button {
                                Task { await loadRecipes() }
                            } label: {
                                Label("Refresh recipes", fridgeIcon: .iconRefresh)
                            }
                        }
                    } else if !answer.isEmpty {
                        Text(answer).textSelection(.enabled)
                    } else {
                        suggestions
                    }
                    if let errorMessage {
                        Label { Text(errorMessage) } icon: { FridgeIcon(.iconAlert) }
                            .font(FridgeType.detail)
                            .foregroundStyle(Freshness.expired.color)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .id(update == nil ? recipes?.first?.recipe.key : nil)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if canUseAssistant && !isWorking, let update, !saved {
                    reviewActions(update)
                } else if canUseAssistant && !isWorking, update == nil, let recipe = recipes?.first?.recipe {
                    dinnerActions(recipe)
                } else if canUseAssistant && (mode == .ask || mode == .scan) && (update == nil || saved) {
                    composer
                }
            }
        }
    }

    private var signIn: some View {
        VStack(alignment: .leading, spacing: 16) {
            if mode == .plate {
                assistantHeading("What was on your plate?")
                Text("Mistral uses your plate photo and available groceries to estimate nutrition and suggest fridge deductions. Review before logging. Saving a small photo on this iPhone is optional.")
            } else if mode == .recipes {
                assistantHeading("Cook what you have.")
                Text("I'll look for meals that use what's expiring first. You decide when to take ingredients out of your fridge.")
            } else {
                assistantHeading("Tell me what changed.")
                Text("Try \"I bought six eggs and used two.\" I'll update your fridge and keep the count for you.")
            }
            Text("Continue with Apple to use the assistant. Mistral processes your message and groceries or the photo you choose. Recipes also use your kitchen settings, food exclusions, taste and portion preferences. Workout data stays on this iPhone.")
                .font(FridgeType.detail).foregroundStyle(Palette.muted)
            SignInWithAppleButton(.continue) { _ in } onCompletion: { result in
                do {
                    let authorization = try result.get()
                    guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                          let data = credential.identityToken, let token = String(data: data, encoding: .utf8)
                    else { throw APIError.unauthorized }
                    Task { await connect(token) }
                } catch {
                    errorMessage = "Sign-in didn't finish. Your fridge is unchanged."
                }
            }
            .signInWithAppleButtonStyle(.black)
            .frame(height: 50)
            .disabled(isWorking)
            SampleFridgeButton()
            Button("Add manually") { adding = true }.frame(minHeight: 44)
        }
    }

    private func assistantHeading(_ title: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            FridgeMark(image: mode == .scan ? .fridgeCamera : mode == .recipes ? .fridgeChef : .fridgeAssistant)
                .frame(width: 76, height: 76)
            Text(title).fridgeHeading(FridgeType.heading)
        }
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 12) {
            assistantHeading("What changed in your fridge?")
            Text("Tell me what you bought or used, or ask for a meal idea.").foregroundStyle(Palette.muted)
            ForEach(["I bought 6 eggs. They expire tomorrow.", "What should I use first?", "Move my check-in to 7 PM."], id: \.self) { example in
                Button {
                    message = example
                    typing = true
                } label: {
                    HStack {
                        Text(example).multilineTextAlignment(.leading)
                        Spacer()
                        FridgeIcon(.iconSuggest, size: 19).foregroundStyle(Color.accentColor)
                    }
                    .padding(14)
                    .foregroundStyle(Palette.ink)
                    .softSurface()
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 12) {
            Button {
                typing = false
                if saved { update = nil; saved = false }
                photoOptions = true
            } label: {
                FridgeIcon(.iconCamera, size: 31)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Scan fridge")
            TextField("Ask or update your fridge", text: $message, axis: .vertical)
                .font(FridgeType.body)
                .focused($typing)
                .lineLimit(1...5)
                .padding(.vertical, 12)
            Button {
                Task { await ask() }
            } label: {
                FridgeIcon(.iconSend, size: 38).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Send")
            .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || message.count > 1000)
        }
        .disabled(isWorking)
        .padding(12)
        .background(.regularMaterial)
    }

    private func changes(_ batch: AssistantUpdate) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(saved ? (mode == .plate ? "Plate logged" : "Fridge updated") : "Review changes", fridgeIcon: saved ? .iconDone : .iconReview, size: 26)
                .fridgeHeading(FridgeType.heading)
            if mode == .plate, let plate { MacroLabel(macros: plate.nutrition) }
            if !saved, let scanPreview {
                ReviewPhoto(image: scanPreview, edits: batch.edits, skipped: skipped, toggle: toggleEdit)
                if batch.edits.contains(where: { $0.bounds != nil }) {
                    Text("Tap a number or a row to include or skip it. Locations are approximate.")
                        .font(FridgeType.detail).foregroundStyle(Palette.muted)
                }
                FreshnessNotice()
            }
            if saved, mode == .recipes {
                let rescued = batch.edits.compactMap { edit -> String? in
                    guard let expiry = edit.before?.expiresAt, expiry >= .now, expiry.timeIntervalSinceNow <= 48 * 3600 else { return nil }
                    return edit.before?.food.name
                }
                if !rescued.isEmpty {
                    Label("Used just in time: \(rescued.joined(separator: ", "))", fridgeIcon: .iconStars)
                        .font(FridgeType.label).foregroundStyle(Palette.cherry)
                }
            }
            ForEach(batch.edits.indices, id: \.self) { index in
                let edit = batch.edits[index]
                if !saved || !skipped.contains(edit.id) {
                    Button {
                        toggleEdit(edit.id)
                    } label: {
                        HStack(spacing: 12) {
                            let food = edit.after?.food ?? edit.before?.food
                            FridgeIcon(GroceryIcon.image(for: food?.name ?? "", category: food?.category), size: 32)
                            VStack(alignment: .leading, spacing: 3) {
                                let prefix = !saved && scanPreview != nil && edit.bounds != nil ? "\(index + 1). " : ""
                                Text(prefix + (food?.name ?? "")).font(FridgeType.label)
                                Text(detail(edit)).font(FridgeType.detail).foregroundStyle(Palette.muted)
                            }
                            Spacer()
                            if !saved {
                                FridgeIcon(skipped.contains(edit.id) ? .iconUnchecked : .iconDone)
                            }
                        }
                        .padding(14)
                        .foregroundStyle(Palette.ink)
                        .softSurface()
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(!saved && !skipped.contains(edit.id) ? .isSelected : [])
                    .disabled(saved)
                }
            }
            if batch.newHour != batch.oldHour {
                Label("Daily check-in: \(UserProfile.label(forHour: batch.newHour))", fridgeIcon: .iconClock)
            }
            if saved {
                Button { save(batch, undo: true) } label: {
                    Label("Undo changes", fridgeIcon: .iconUndo)
                }
                .accessibilityIdentifier("undoChanges")
            }
        }
    }

    private func toggleEdit(_ id: String) {
        if !skipped.insert(id).inserted { skipped.remove(id) }
        Haptics.tick()
    }

    private func reviewActions(_ batch: AssistantUpdate) -> some View {
        FittingRow {
            Button("Discard", role: .cancel) {
                update = nil
                scanPreview = nil
                output = nil
                errorMessage = nil
            }.frame(minHeight: 44)
            Button { save(batch) } label: {
                Text("Apply changes").frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryActionStyle())
            .disabled(skipped.count == batch.edits.count && batch.oldHour == batch.newHour)
        }
        .padding(.horizontal, 16).padding(.vertical, 12).background(.regularMaterial)
    }

    private func dinnerActions(_ recipe: RecipeSuggestion) -> some View {
        let bookmarked = profile.memory.bookmarks.contains { $0.key == recipe.key }
        return FittingRow {
            HStack(spacing: 12) {
                Button("Skip") { skip(recipe) }.frame(minWidth: 44, minHeight: 44)
                Button { bookmark(recipe) } label: {
                    Label(bookmarked ? "Saved" : "Save", fridgeIcon: bookmarked ? .iconDone : .iconStars)
                        .frame(minHeight: 44)
                }.accessibilityLabel("Save recipe")
            }
            Button(action: startCooking) {
                Text("Cook mode").frame(maxWidth: .infinity)
            }.buttonStyle(PrimaryActionStyle())
        }
        .font(FridgeType.label)
        .padding(.horizontal, 16).padding(.vertical, 12).background(.regularMaterial)
    }

    private func detail(_ edit: AssistantUpdate.Edit) -> String {
        guard let after = edit.after else { return "Remove from fridge" }
        let amount = after.food.amount
        let change = edit.before.map { "\($0.food.amount.isEmpty ? "1" : $0.food.amount) to \(amount.isEmpty ? "1" : amount)" } ?? "Add \(amount)"
        let date = after.expiresAt?.formatted(date: .abbreviated, time: .omitted)
        return change + (date.map { " - Expires \($0)" } ?? " - No expiry date")
    }

    private func connect(_ identity: String) async {
        isWorking = true
        defer { isWorking = false }
        do {
            let token = try await APIClient.shared.signIn(identityToken: identity)
            KeychainStore.set(token, for: APIClient.assistantKey)
            guard KeychainStore.get(APIClient.assistantKey) != nil else { throw APIError.unauthorized }
            signedIn = true
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func ask(photo: Data? = nil) async {
        guard !isWorking else { return }
        typing = false
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        let original = items.filter { $0.frozenAt == nil && (photo != nil || (!$0.reserved && $0.claimedBy == nil)) }
            .map(AssistantUpdate.Snapshot.init)
        let hour = profile.checkinHour
        do {
            let plan = try await APIClient.shared.ask(photo == nil ? message : nil, photo: photo, inventory: original.map(\.food), consent: AIConsent(profile))
            let batch = try AssistantUpdate(plan, original: original, hour: hour, smartTiming: profile.kitchen.smartTiming)
            skipped.removeAll()
            message = ""
            saved = false
            update = batch.isEmpty ? nil : batch
            scanPreview = batch.isEmpty ? nil : photo.flatMap { UIImage(data: $0) }
            answer = batch.isEmpty ? plan.message : ""
            let details = batch.edits.map { edit in
                let name = edit.after?.food.name ?? edit.before?.food.name ?? ""
                return "\(name): \(detail(edit))"
            }
            output = (photo == nil ? "answer" : "scan", ([plan.message] + details).joined(separator: "\n"))
            photoOptions = batch.isEmpty && photo != nil
            if !batch.isEmpty && photo == nil && !batch.needsReview { save(batch) }
        } catch APIError.unauthorized {
            KeychainStore.set(nil, for: APIClient.assistantKey)
            signedIn = false
            errorMessage = APIError.unauthorized.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var recentlyCooked: Set<String> {
        let cutoff = Date.now.addingTimeInterval(-2 * 3600)
        return Set(profile.memory.events.filter { $0.kind == .cooked && $0.date >= cutoff }
            .flatMap(\.foods).map { $0.name.foodKey })
    }

    private func analyzePlate(_ data: Data) async {
        guard !isWorking else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        let original = items.filter { $0.available }.map(AssistantUpdate.Snapshot.init)
        do {
            guard let estimate = try await APIClient.shared.estimatePlate(photo: data, inventory: original.map(\.food), consent: AIConsent(profile)) else {
                errorMessage = "No meal detected. Try a clearer view of your plate."
                return
            }
            // Validate every index before letting the review controls address the snapshot.
            _ = try AssistantUpdate(plate: estimate, thumbnail: nil, original: original, hour: profile.checkinHour)
            plateStock = original
            plate = estimate
            output = ("plate", estimate.title + ReportMenu.estimates(estimate.nutrition))
        } catch APIError.unauthorized {
            KeychainStore.set(nil, for: APIClient.assistantKey)
            signedIn = false
            errorMessage = APIError.unauthorized.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func logPlate(_ estimate: PlateEstimate, photo: Data?) {
        guard !saved else { return }
        do {
            let batch = try AssistantUpdate(plate: estimate, thumbnail: photo, original: plateStock, hour: profile.checkinHour)
            save(batch)
            if saved {
                update = batch
                Haptics.notify(.success)
            }
        } catch { errorMessage = error.localizedDescription }
    }

    private var recipeStock: [FridgeItem] {
        let kitchen = profile.kitchen
        return items.filter { $0.available && swaps[$0.id] == nil && kitchen.permits($0.name) }
    }

    private var remixControls: some View {
        DisclosureGroup("Remix dinner") {
            VStack(alignment: .leading, spacing: 10) {
                Text(maxMinutes.map { "Up to \($0) min" } ?? "Any cooking time")
                Slider(value: Binding(get: { Double(maxMinutes ?? 30) }, set: { maxMinutes = Int($0) }),
                       in: 5...30, step: 1, onEditingChanged: { editing in
                    if !editing { Task { await loadRecipes() } }
                })
                .accessibilityLabel("Maximum cooking time")
                .onChange(of: maxMinutes) { Haptics.tick() }
                Picker("Focus", selection: $focus) {
                    Text("Usual").tag(nil as String?)
                    Text("More protein").tag("More protein" as String?)
                    Text("Lighter").tag("Lighter" as String?)
                }.pickerStyle(.menu)
                    .onChange(of: focus) { Task { await loadRecipes() } }
                Button("Reset remix") {
                    swaps.removeAll()
                    maxMinutes = nil
                    if focus == nil { Task { await loadRecipes() } } else { focus = nil }
                }
            }.padding(.top, 12)
        }.font(FridgeType.label)
    }

    private func swap(_ old: String, _ new: String) {
        swaps[old] = new
        Task { await loadRecipes() }
    }

    private func loadRecipes() async {
        guard !isWorking else { return }
        isWorking = true
        errorMessage = nil
        recipes = nil
        defer { isWorking = false }
        let kitchen = profile.kitchen
        let original = recipeStock.map(AssistantUpdate.Snapshot.init)
        let stock = original.map(\.food)
        do {
            #if !IPHONE_PREVIEW
            async let workout = MealContext.recovery(enabled: kitchen.useWorkouts)
            weather = await MealContext.weather(city: kitchen.weatherCity)
            recovery = await workout
            #endif
            var brief = RecipeBrief(kitchen: kitchen, memory: profile.memory, stock: stock, mood: mood, energy: energy, weather: weather)
            let required = requiredIDs.union(swaps.values).subtracting(swaps.keys)
            brief.required = original.indices.filter { required.contains(original[$0].id) }
            guard brief.required.count == required.count else { throw APIError.http(422) }
            brief.maxMinutes = maxMinutes
            brief.focus = focus
            #if IPHONE_PREVIEW
            let ideas = OfflineRecipes.ideas(stock: stock, brief: brief)
            #else
            let ideas = try await APIClient.shared.recipes(inventory: stock, kitchen: brief, consent: AIConsent(profile))
            #endif
            let ranked = ideas.filter { recipe in
                kitchen.permits(recipe) && recipe.minutes <= (maxMinutes ?? 360) &&
                    Set(recipe.ingredients.map(\.index)).isSuperset(of: brief.required)
            }.sorted { brief.rank($0, recovery: recovery) > brief.rank($1, recovery: recovery) }
            recipes = try ranked.prefix(3).map { recipe in
                let batch = try AssistantUpdate(recipe: recipe, original: original, hour: profile.checkinHour)
                return RecipeIdeasView.Option(recipe: recipe, batch: batch)
            }
        } catch APIError.unauthorized {
            KeychainStore.set(nil, for: APIClient.assistantKey)
            signedIn = false
            errorMessage = APIError.unauthorized.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func skip(_ recipe: RecipeSuggestion) {
        profile.memory.record(KitchenEvent(kind: .skipped, recipe: recipe))
        advance(recipe)
        Haptics.tick()
    }

    private func startCooking() {
        Haptics.confirm()
        guiding = true
    }

    private func bookmark(_ recipe: RecipeSuggestion) {
        if !profile.memory.bookmarks.contains(where: { $0.key == recipe.key }) {
            profile.memory.bookmarks.insert(recipe, at: 0)
        }
        Haptics.confirm()
        advance(recipe)
    }

    private func advance(_ recipe: RecipeSuggestion) {
        recipes?.removeAll { $0.recipe.key == recipe.key }
    }

    private func cook(_ batch: AssistantUpdate) {
        guard !saved else { return }
        let today = Calendar.current.startOfDay(for: .now)
        guard batch.edits.allSatisfy({ ($0.before?.expiresAt ?? .distantFuture) >= today }) else {
            errorMessage = "An ingredient is past its date. Refresh to get new ideas."
            return
        }
        save(batch)
        if saved {
            guiding = false
            Haptics.confirm()
            update = batch
        }
    }

    private func save(_ batch: AssistantUpdate, undo: Bool = false) {
        do {
            try batch.save(in: context, profile: profile, excluding: skipped, undo: undo)
            scanPreview = nil
            errorMessage = nil
            saved = !undo
            if undo {
                update = nil
                output = nil
                answer = "Changes undone."
            }
        } catch {
            errorMessage = "Couldn't save those changes. Check your fridge and try again."
        }
    }
}
