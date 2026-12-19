import AuthenticationServices
import SwiftData
import SwiftUI

struct AssistantView: View {
    enum Mode: String, Identifiable {
        case ask, scan, recipes
        var id: String { rawValue }
    }

    let profile: UserProfile
    let mode: Mode
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var colorScheme
    @Query(sort: \FridgeItem.expiresAt) private var items: [FridgeItem]
    @State private var signedIn = KeychainStore.get(APIClient.assistantKey) != nil
    @State private var isScanning = false
    @State private var openedCamera = false
    @State private var isWorking = false
    @State private var message = ""
    @State private var answer = ""
    @State private var errorMessage: String?
    @State private var update: AssistantUpdate?
    @State private var recipes: [RecipeIdeasView.Option]?
    @State private var skipped = Set<String>()
    @State private var saved = false
    @FocusState private var typing: Bool

    private var canUseAssistant: Bool {
        #if DEBUG
        if mode == .recipes, APIClient.recipeFixture != nil { return true }
        #endif
        return signedIn
    }

    var body: some View {
        NavigationStack {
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
                    } else if mode == .recipes {
                        if let recipes {
                            RecipeIdeasView(options: recipes, cook: cook)
                        }
                        if errorMessage != nil {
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
            .scrollDismissesKeyboard(.interactively)
            .fridgeBackground(hour: 15)
            .safeAreaInset(edge: .bottom) {
                if signedIn && mode != .recipes && (update == nil || saved) { composer }
            }
            .fridgeNavigationTitle(Text(mode == .recipes ? "Recipes" : "Ask Fridgely"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.disabled(isWorking)
                }
            }
            .interactiveDismissDisabled(isWorking)
            .fullScreenCover(isPresented: $isScanning) {
                ScanView { image in
                    guard let data = ImageCompressor.jpeg(from: image) else {
                        errorMessage = "Couldn't read the photo. Please try again."
                        return
                    }
                    Task { await ask(photo: data) }
                }
                .ignoresSafeArea()
            }
            .onAppear {
                openCameraIfNeeded()
            }
            .task(id: canUseAssistant) {
                if mode == .recipes, canUseAssistant, recipes == nil { await loadRecipes() }
            }
        }
    }

    private func openCameraIfNeeded() {
        guard signedIn, mode == .scan, !openedCamera else { return }
        openedCamera = true
        isScanning = true
    }

    private var signIn: some View {
        VStack(alignment: .leading, spacing: 16) {
            if mode == .recipes {
                assistantHeading("Cook what you have.")
                Text("I'll look for meals that use what's expiring first. You decide when to take ingredients out of your fridge.")
            } else {
                assistantHeading("Tell me what changed.")
                Text("Try \"I bought six eggs and used two.\" I'll update your fridge and keep the count for you.")
            }
            Text("Continue with Apple to use the assistant. Mistral processes your message and grocery list or the photo you choose. Photo results are yours to review before saving.")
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
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(height: 50)
            .disabled(isWorking)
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
                isScanning = true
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
        .padding(10)
        .background(.regularMaterial)
    }

    private func changes(_ batch: AssistantUpdate) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(saved ? "Fridge updated" : "Review changes", fridgeIcon: saved ? .iconDone : .iconReview, size: 26)
                .fridgeHeading(FridgeType.heading)
            ForEach(batch.edits) { edit in
                if !saved || !skipped.contains(edit.id) {
                    Button {
                        if !skipped.insert(edit.id).inserted { skipped.remove(edit.id) }
                    } label: {
                        HStack(spacing: 12) {
                            let food = edit.after?.food ?? edit.before?.food
                            FridgeIcon(GroceryIcon.image(for: food?.name ?? "", category: food?.category), size: 32)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(food?.name ?? "").font(FridgeType.label)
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
            } else {
                Button("Apply changes") { save(batch) }
                    .buttonStyle(PrimaryActionStyle())
                    .disabled(skipped.count == batch.edits.count && batch.oldHour == batch.newHour)
                Button("Discard", role: .cancel) {
                    update = nil
                    errorMessage = nil
                }
            }
        }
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
            openCameraIfNeeded()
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
        let original = items.map(AssistantUpdate.Snapshot.init)
        let hour = profile.checkinHour
        do {
            let plan = try await APIClient.shared.ask(photo == nil ? message : nil, photo: photo, inventory: original.map(\.food))
            let batch = try AssistantUpdate(plan, original: original, hour: hour)
            skipped.removeAll()
            message = ""
            saved = false
            update = batch.isEmpty ? nil : batch
            answer = batch.isEmpty ? plan.message : ""
            if !batch.isEmpty && photo == nil && !batch.needsReview { save(batch) }
        } catch APIError.unauthorized {
            KeychainStore.set(nil, for: APIClient.assistantKey)
            signedIn = false
            errorMessage = APIError.unauthorized.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadRecipes() async {
        guard !isWorking else { return }
        isWorking = true
        errorMessage = nil
        recipes = nil
        defer { isWorking = false }
        let original = items.filter { $0.freshness != .expired }.map(AssistantUpdate.Snapshot.init)
        do {
            let ideas = try await APIClient.shared.recipes(inventory: original.map(\.food))
            recipes = try ideas.map { recipe in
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

    private func cook(_ batch: AssistantUpdate) {
        guard !saved else { return }
        let today = Calendar.current.startOfDay(for: .now)
        guard batch.edits.allSatisfy({ ($0.before?.expiresAt ?? .distantFuture) >= today }) else {
            errorMessage = "An ingredient is past its date. Refresh to get new ideas."
            return
        }
        save(batch)
        if saved {
            Haptics.confirm()
            update = batch
        }
    }

    private func save(_ batch: AssistantUpdate, undo: Bool = false) {
        do {
            try batch.save(in: context, profile: profile, excluding: skipped, undo: undo)
            errorMessage = nil
            saved = !undo
            if undo {
                update = nil
                answer = "Changes undone."
            }
        } catch {
            errorMessage = "Couldn't save those changes. Check your fridge and try again."
        }
    }
}
