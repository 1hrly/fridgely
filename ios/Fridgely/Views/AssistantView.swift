import AuthenticationServices
import SwiftData
import SwiftUI
import UIKit

struct AssistantView: View {
    enum Mode: String, Identifiable {
        case ask, scan, recipes, plate
        var id: String { rawValue }

        var generationMascot: ImageResource {
            switch self {
            case .ask: .fridgeSend
            case .scan: .fridgeReadPhoto
            case .recipes: .fridgeSimmer
            case .plate: .fridgePortion
            }
        }

        var accessMascot: ImageResource {
            switch self {
            case .ask: .fridgeConnect
            case .scan: .fridgeOpenShelf
            case .recipes: .fridgeMenu
            case .plate: .fridgeCutlery
            }
        }
    }

    private enum Activity {
        case signIn, reply, scan, plate, prepareRecipes, generateRecipes

        var label: String {
            switch self {
            case .signIn: "Signing in"
            case .reply: "Thinking"
            case .scan: "Looking for groceries and dates"
            case .plate: "Matching ingredients to your plate"
            case .prepareRecipes: "Checking your kitchen preferences"
            case .generateRecipes:
                "Generating recipes"
            }
        }
    }

    let profile: UserProfile
    let mode: Mode
    var closeChat: (() -> Void)? = nil
    var chatActive = true
    var pageOffset: CGFloat = 0
    var mood: Craving?
    var energy: CookingEnergy = .automatic
    var requiredIDs: Set<String> = []
    #if IPHONE_PREVIEW
    @State private var guestChecked = false
    var archiveCheck = false
    var chatCheck: ((Bool) -> Void)? = nil
    #endif
    @State private var maxMinutes: Int?
    @State private var focus: String?
    @State private var swaps: [String: String] = [:]
    @State private var weather: String?
    @State private var recovery = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \FridgeItem.expiresAt) private var items: [FridgeItem]
    @State private var signedIn = APIClient.hasAssistantSession
    @State private var photoOptions = false
    @State private var adding = false
    @State private var activity: Activity?
    private struct Conversation: Identifiable, Codable {
        // Never serialize executable proposals, snapshots or undo handles.
        enum CodingKeys: CodingKey { case id, draft, turns }
        var id = UUID()
        var draft = ""
        var turns: [ChatTurn] = []
        var result: (kind: String, text: String)?
        var review: AssistantUpdate?
        var excluded = Set<String>()
        var applied = false

        var title: String { String((turns.first?.question ?? draft).prefix(48)) }
    }

    @Environment(\.scenePhase) private var chatPhase
    @State private var restored = false
    @State private var archiveFailure: String?
    @State private var otherChats: [Conversation] = []
    @State private var conversationID = UUID()
    @State private var confirmingDelete = false
    @State private var message = ""
    @State private var searchingStock = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    private var chatMotion: Bool { !reduceMotion && !voiceOver }
    @State private var animatedTurn: Int?
    @State private var history: [ChatTurn] = []
    @State private var replyTask: Task<AssistantPlan, Error>?
    @State private var pendingQuestion: String?
    @State private var requestingChatAccess = false
    @State private var chatPosition = ScrollPosition(edge: .top)
    @State private var answer = ""
    @State private var output: (kind: String, text: String)?
    @State private var errorMessage: String?
    @State private var update: AssistantUpdate?
    @State private var recipes: [RecipeIdeasView.Option]?
    @State private var guiding = false
    @State private var plate: PlateEstimate?
    @State private var plateStock: [AssistantUpdate.Snapshot] = []
    @State private var thumbnail: Data?
    @State private var scanStage: ScanFeedback.Stage?
    @State private var scanPreview: UIImage?
    @State private var skipped = Set<String>()
    @State private var saved = false
    @FocusState private var typing: Bool

    private var chatting: Bool { mode == .ask || pendingQuestion != nil || !history.isEmpty }
    private var isWorking: Bool { activity != nil }

    private var needsConsent: Bool {
        profile.aiConsentVersion != AIConsent.version
    }

    private var canUseAssistant: Bool {
        guard !needsConsent else { return false }
        #if DEBUG
        if mode == .ask, APIClient.chatFixture != nil { return true }
        if mode == .scan, APIClient.scanFixture != nil { return true }
        if mode == .recipes, APIClient.recipeFixture != nil { return true }
        if mode == .plate, APIClient.plateFixture != nil { return true }
        #endif
        #if IPHONE_PREVIEW
        return APIClient.hasAssistantSession || basketCheck
        #else
        return signedIn
        #endif
    }

    private var title: String {
        if needsConsent && (!chatting || requestingChatAccess) { return "AI processing" }
        if chatting { return "Ask Fridgely" }
        return mode == .recipes ? "Dinner Deck" : mode == .plate ? "Snap plate" : "Scan fridge"
    }

    private var hasConversation: Bool { !history.isEmpty || !message.isEmpty }

    private var currentChat: Conversation {
        Conversation(id: conversationID, draft: pendingQuestion ?? message, turns: history,
                     result: output, review: update, excluded: skipped, applied: saved)
    }

    private func restoreChats() {
        guard mode == .ask, !restored else { return }
        do {
            if let data = profile.chatArchive {
                let chats = try JSONDecoder().decode([Conversation].self, from: data)
                otherChats = Array(chats.dropFirst())
                if let active = chats.first { displayChat(active) }
            }
            restored = true
        } catch {
            archiveFailure = "Saved chats couldn't be opened. The original data has been kept."
        }
    }

    @discardableResult
    private func persistChats() -> Bool {
        guard mode == .ask, restored, profile.modelContext != nil else { return false }
        let previous = profile.chatArchive
        do {
            var chats = [currentChat] + otherChats
            for index in chats.indices where chats[index].review != nil && !chats[index].applied && chats[index].turns.last?.outcome == nil {
                if let last = chats[index].turns.indices.last { chats[index].turns[last].outcome = .discarded }
            }
            let data = chats.count == 1 && !hasConversation && pendingQuestion == nil
                ? nil : try JSONEncoder().encode(chats)
            if previous != data {
                profile.chatArchive = data
                try context.save()
            }
            archiveFailure = nil
            return true
        } catch {
            profile.chatArchive = previous
            archiveFailure = "Couldn't save chats on this iPhone. Please try again."
            return false
        }
    }

    private func openChat(_ next: Conversation, discardCurrent: Bool = false) {
        let previous = currentChat
        let others = otherChats
        if !discardCurrent && hasConversation { otherChats.insert(previous, at: 0) }
        otherChats.removeAll { $0.id == next.id }
        displayChat(next)
        if !persistChats() {
            otherChats = others
            displayChat(previous)
        }
    }

    private func displayChat(_ next: Conversation) {
        typing = false
        conversationID = next.id
        message = next.draft
        animatedTurn = nil
        history = next.turns
        output = next.result
        update = next.review
        skipped = next.excluded
        saved = next.applied
        errorMessage = nil
        chatPosition = ScrollPosition(edge: history.isEmpty ? .top : .bottom)
    }

    private var conversations: some View {
        Menu {
            Button("New Chat", image: .kitPlus) { openChat(Conversation()) }
                .disabled(!hasConversation)
            if !otherChats.isEmpty {
                Section("Other chats") {
                    ForEach(otherChats) { chat in
                        Button { openChat(chat) } label: { Text(verbatim: chat.title) }
                    }
                }
            }
            Button("Delete Chat", image: .kitTrash, role: .destructive) { confirmingDelete = true }
                .disabled(!hasConversation)
            Text("Chats are saved on this iPhone.")
        } label: {
            FridgeIcon(.kitDotsHorizontal)
        }
        .accessibilityLabel("Chat options")
        .accessibilityIdentifier("chatOptions")
        .disabled(isWorking)
        .confirmationDialog("Delete this chat?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Chat", role: .destructive) { openChat(Conversation(), discardCurrent: true) }
        } message: {
            Text("This removes the conversation and any pending review. Applied changes will stay saved.")
        }
    }

    private var sheetContent: some View {
        NavigationStack {
            content
                .scrollDismissesKeyboard(.interactively)
                .fridgeBackground()
                .fridgeNavigationTitle(Text(title))
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        if chatting && !requestingChatAccess {
                            Button { searchingStock = true } label: { FridgeIcon(.kitSearch) }
                                .accessibilityLabel("Search fridge")
                                .accessibilityIdentifier("chatSearch")
                        } else if let recipe = recipes?.first?.recipe {
                            ReportMenu(recipe: recipe).id(recipe.key)
                        } else if let output, !chatting {
                            ReportMenu(kind: output.kind, content: output.text)
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        if mode == .ask && !requestingChatAccess { conversations }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }.disabled(isWorking)
                    }
                }
        }
    }

    var body: some View {
        Group {
            if let closeChat {
                VStack(spacing: 0) {
                    AppScreenHeader(title: "Ask") {
                        if !requestingChatAccess {
                            Button { searchingStock = true } label: {
                                FridgeIcon(.kitSearch).frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Search fridge")
                            .accessibilityIdentifier("chatSearch")
                        }
                    } trailing: {
                        HStack(spacing: DS.inset) {
                            if !requestingChatAccess { conversations.frame(width: 44, height: 44) }
                            Button("Done", action: closeChat)
                                .frame(minHeight: 44)
                                #if IPHONE_PREVIEW
                                .interactionCheck("Done")
                                #endif
                        }
                    }
                    content.scrollDismissesKeyboard(.interactively)
                        .offset(x: pageOffset)
                }
                .toolbar(.hidden, for: .navigationBar)
                .onChange(of: chatActive) {
                    if !chatActive { typing = false; persistChats() }
                }
            } else {
                sheetContent
            }
        }
        .interactiveDismissDisabled(isWorking)
        .onAppear { restoreChats() }
        .onDisappear { persistChats() }
        .onChange(of: chatPhase) { if chatPhase != .active { persistChats() } }
        .task(id: message) {
            guard mode == .ask, restored, pendingQuestion == nil else { return }
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            persistChats()
        }
        #if IPHONE_PREVIEW
        .task {
            if basketCheck { await captureBasket(); return }
            if let name = APIClient.guestCheck, !guestChecked {
                guestChecked = true
                await checkGuest(name)
                return
            }
            if archiveCheck { await verifySavedChats(); return }
            let args = ProcessInfo.processInfo.arguments
            if mode == .ask && ["-uiTesting", "-screenCheck", "-chatMotionCheck"].allSatisfy({ args.contains($0) }) {
                await captureBubbleMotion()
                return
            }
            guard let chatCheck else { return }
            restoreChats()
            history = [ChatTurn(question: "How many eggs?", answer: "6 eggs.")]
            message = "What about tomatoes?"
            openChat(Conversation())
            guard history.isEmpty, message.isEmpty, let first = otherChats.first else { chatCheck(false); return }
            message = "Second draft"
            openChat(first)
            guard history.first?.answer == "6 eggs.",
                  message == "What about tomatoes?" else { chatCheck(false); return }
            openChat(Conversation(), discardCurrent: true)
            try? await Task.sleep(for: .milliseconds(650))
            chatCheck(history.isEmpty && message.isEmpty && otherChats.count == 1 && otherChats.first?.draft == "Second draft")
        }
        #endif
        .sheet(isPresented: $searchingStock) {
            ChatStockSearch(items: chatStock)
        }
        .sheet(isPresented: $adding) { ItemEditorView() }
        .sheet(isPresented: $photoOptions, onDismiss: { signedIn = APIClient.hasAssistantSession }) {
            AssistantView(profile: profile, mode: .scan)
        }
        .task(id: canUseAssistant) {
            guard canUseAssistant else { return }
            if requestingChatAccess {
                requestingChatAccess = false
                await ask()
                return
            }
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

    #if IPHONE_PREVIEW
    private var basketCheck: Bool {
        mode == .scan && ["-uiTesting", "-screenCheck", "-basketCheck"].allSatisfy { ProcessInfo.processInfo.arguments.contains($0) }
    }

    private func captureBasket() async {
        do {
            let foods: [(String, Double, String?)] = [
                ("Oranges", 2, nil), ("Quail eggs", 10, nil), ("Cabbage", 1, nil),
                ("Tomatoes", 4, nil), ("Cucumbers", 3, nil), ("Fresh baby spinach", 125, "g")
            ]
            let changes = foods.enumerated().map { i, entry in
                let x = CGFloat(i % 3) * 0.3 + 0.05
                let y: CGFloat = i < 3 ? 0.2 : 0.65
                let box = ScanBounds(left: x, top: y, right: x + 0.2, bottom: y + 0.2)
                let food = AssistantFood(name: entry.0, category: nil, quantity: entry.1, unit: entry.2, expiry: nil)
                return AssistantPlan.Change(index: -1, item: food, bounds: i == 5 ? nil : box, alternateCount: i == 3 ? 5 : nil)
            }
            // Stock the review recognizes: bananas are skipped, mint may be the parsley already on the list.
            let stock = try ["Parsley", "Bananas"].map {
                try AssistantUpdate.Snapshot(food: AssistantFood(name: $0, category: "Produce", quantity: 1, unit: nil, expiry: nil), replacing: nil)
            }
            let mint = AssistantPlan.Change(index: -1, item: AssistantFood(name: "Mint", category: "Produce", quantity: 1, unit: nil, expiry: nil),
                                            possibleMatch: 0)
            var plan = AssistantPlan(message: "Review", changes: changes + [mint], checkinHour: nil)
            plan.alreadyStocked = [.init(index: 1)]
            let batch = try AssistantUpdate(plan, original: stock, hour: profile.checkinHour, source: .scanIn)
            skipped = Set(batch.edits.filter { $0.possibleMatch != nil }.map(\.id))
            update = batch
            scanPreview = UIImage(named: "SampleFridge.jpg")
            scanStage = .matched(batch.edits.count)
            try await Task.sleep(for: .milliseconds(740))
            try LiveMistralCheck.capture("Flight")
            try await Task.sleep(for: .milliseconds(1160))
            try LiveMistralCheck.capture("Catch")
            try await Task.sleep(for: .milliseconds(1450))
            try LiveMistralCheck.capture("Basket")
            self.update?.setScanCount(5, for: batch.edits[3].id)
            toggleEdit(batch.edits[1].id)
            try await Task.sleep(for: .milliseconds(400))
            try LiveMistralCheck.capture("Skipped")
            guard let corrected = self.update else { return }
            save(corrected)
            try await Task.sleep(for: .milliseconds(500))
            try LiveMistralCheck.capture("Applied")
            if saved { save(corrected, undo: true) }
        } catch { errorMessage = error.localizedDescription }
    }

    // Explicit in-memory checks. Each launch sends only one approved request.
    private func checkGuest(_ name: String) async {
        let folder = FileManager.default.temporaryDirectory
        let file = folder.appendingPathComponent(name + ".txt")
        func record(_ line: String) {
            try? line.write(to: file, atomically: true, encoding: .utf8)
        }
        record("Starting")
        do {
            try await Task.sleep(for: .milliseconds(650))
            guard canUseAssistant, !needsConsent else { record("FAIL access"); return }
            let before = items.map(\.id)
            if mode == .ask {
                message = "How many eggs are in my fridge? Answer with just the number."
                await ask()
                guard let reply = history.last?.answer, errorMessage == nil else {
                    record("FAIL " + (errorMessage ?? "no reply")); return
                }
                record("PASS " + reply)
                return
            }
            try LiveMistralCheck.capture(name + "Picker")
            let image: UIImage?
            if name == "GuestPhoto" {
                let url = folder.appendingPathComponent("GuestPhoto.png")
                defer { try? FileManager.default.removeItem(at: url) }
                image = UIImage(data: try Data(contentsOf: url))
            } else {
                image = UIImage(named: "SampleFridge.jpg")
            }
            guard let image, let jpeg = ImageCompressor.jpeg(from: image) else { record("FAIL image"); return }
            record("Scanning")
            let start = ContinuousClock.now
            await ask(photo: jpeg)
            let duration = start.duration(to: .now)
            try await Task.sleep(for: .milliseconds(450))
            try LiveMistralCheck.capture(name + "Result")
            guard let update, !update.isEmpty, errorMessage == nil,
                  before == items.map(\.id), !saved else {
                record("FAIL " + (errorMessage ?? scanStage?.title ?? "no review"))
                return
            }
            try await Task.sleep(for: .seconds(4))
            try LiveMistralCheck.capture(name + "Review")
            let names = update.edits.compactMap { edit in
                let alternative = edit.alternateCount.map { " (or \($0))" } ?? ""
                return edit.after.map { "\($0.food.name) × \($0.food.amount)" + alternative }
            }
            record("PASS " + names.joined(separator: ", ") + " • stock unchanged • \(duration)")
        } catch { record("FAIL " + error.localizedDescription) }
    }

    // Offline fixture in the in-memory screen check. No chat requests or live profile edits.
    private func captureBubbleMotion() async {
        do {
            history = [ChatTurn(question: "Eggs?", answer: "Six.")]
            message = "What can I make with eggs and the vegetables in my fridge?"
            try await Task.sleep(for: .milliseconds(650))
            try LiveMistralCheck.capture("draft")
            let question = message
            pendingQuestion = question
            message = ""
            activity = .reply
            for (name, delay) in [("sending", 95), ("rising", 130), ("waiting", 520)] {
                try await Task.sleep(for: .milliseconds(delay))
                try LiveMistralCheck.capture(name)
            }
            animatedTurn = history.count
            history.append(ChatTurn(question: question, answer: "Try a **vegetable omelet**. Soften the vegetables in a pan, add the beaten eggs and cook until set."))
            pendingQuestion = nil
            activity = nil
            try await Task.sleep(for: .milliseconds(260))
            try LiveMistralCheck.capture("arriving")
            try await Task.sleep(for: .milliseconds(850))
            try LiveMistralCheck.capture("settled")
        } catch { return }
    }

    // Uses only the isolated temporary store selected by -uiTesting -archiveCheck.
    private func verifySavedChats() async {
        restoreChats()
        let args = ProcessInfo.processInfo.arguments
        let phase = args.contains("-seedChats") ? "seed" : args.contains("-deleteChat") ? "delete" : "verify"
        let file = FileManager.default.temporaryDirectory.appending(path: phase + ".txt")
        func finish(_ text: String) { try? text.write(to: file, atomically: true, encoding: .utf8) }
        finish("Running")
        if phase == "seed" {
            try? await Task.sleep(for: .milliseconds(600))
            for prompt in ["Suggest one quick breakfast with oats.", "A different one, please.", "How should I store a cut onion?"] {
                message = prompt
                let request = Task { await ask() }
                if history.isEmpty {
                    for (name, delay) in [("send", 85), ("pop", 150), ("working", 470)] {
                        try? await Task.sleep(for: .milliseconds(delay))
                        try? LiveMistralCheck.capture(name)
                    }
                }
                await request.value
                guard errorMessage == nil, update == nil, history.last?.question == prompt else {
                    finish("FAIL " + (errorMessage ?? "unexpected response")); return
                }
                try? await Task.sleep(for: .milliseconds(1450))
            }
            try? LiveMistralCheck.capture("thread")
            let answers = history.map(\.answer)
            guard Set(answers).count == 3 else { finish("FAIL duplicate"); return }
            message = "Continue this conversation"
            openChat(Conversation())
            message = "Another draft"
            guard persistChats() else { finish("FAIL save"); return }
            finish("PASS " + answers.joined(separator: " | "))
        } else if phase == "delete" {
            guard message == "Another draft", let chat = otherChats.first, chat.turns.count == 3 else {
                finish("FAIL restore"); return
            }
            openChat(chat)
            guard message == "Continue this conversation", history.count == 3 else { finish("FAIL switch"); return }
            message = "Which vegetable did I just ask about?"
            await ask()
            guard history.count == 4, history.last?.answer.lowercased().contains("onion") == true else {
                finish("FAIL follow-up " + (errorMessage ?? history.last?.answer ?? "")); return
            }
            openChat(Conversation(), discardCurrent: true)
            finish(history.isEmpty ? "PASS restored and continued, then deleted" : "FAIL deletion")
        } else {
            finish(history.isEmpty && otherChats.count == 1 && otherChats.first?.draft == "Another draft"
                   ? "PASS deletion survived restart and other chat retained" : "FAIL restart")
        }
    }
    #endif

    private func captured(_ image: UIImage) {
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
        if chatting && !requestingChatAccess {
            chat
        } else if needsConsent {
            AIConsentView(profile: profile)
        } else if let scanStage, scanStage.canReview, let scanPreview, let update {
            ScanBasket(image: scanPreview, edits: update.edits, stocked: update.alreadyStocked) {
                withAnimation(chatMotion ? .easeInOut(duration: 0.34) : nil) { self.scanStage = nil }
            }
            .transition(.opacity)
        } else if let scanStage, let scanPreview {
            ScanFeedback(stage: scanStage, image: scanPreview) {
                self.scanStage = nil
            } retry: {
                self.scanStage = nil
                self.scanPreview = nil
                update = nil
                output = nil
            }
        } else if canUseAssistant, !isWorking, update == nil, let plate {
            PlateReview(plate: plate, original: plateStock, thumbnail: thumbnail, recentlyCooked: recentlyCooked,
                        confirm: logPlate, retake: { self.plate = nil; thumbnail = nil }, errorMessage: errorMessage)
        } else if guiding, let option = recipes?.first, update == nil {
            CookSteps(recipe: option.recipe, available: recipeStock, back: { guiding = false },
                      finish: { cook(option.batch) }, errorMessage: errorMessage, warnAllergens: !profile.kitchen.avoid.isEmpty)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.sectionSpacing) {
                    if let update, update.source == .scanIn, !saved {
                        ProduceCheckReview(edits: update.edits, skipped: skipped)
                    }
                    if !canUseAssistant {
                        signIn
                    } else if let update, update.source == .scanIn, update.edits.contains(where: { $0.before != nil }) {
                        // Existing stock has a fixed quantity. Review it as a check, not a purchase.
                        changes(update)
                    } else if let activity {
                        if mode == .recipes {
                            remixControls.disabled(true)
                            generation(activity).deckSlot().softSurface()
                        } else {
                            generation(activity)
                        }
                    } else if let update, let scanPreview, !saved {
                        ScanGrid(image: scanPreview, edits: update.edits, stocked: update.alreadyStocked, skipped: skipped,
                                 toggle: toggleEdit, dateLabel: dateLabel) { id, count in
                            self.update?.setScanCount(count, for: id)
                            Haptics.tick()
                        }
                    } else if let update {
                        changes(update)
                    } else if mode == .plate || mode == .scan {
                        if !answer.isEmpty { KitMarkdown(text: answer) }
                        ScanView(profile: profile, plate: mode == .plate, onCapture: captured)
                    } else if mode == .recipes {
                        remixControls
                        if let recipes {
                            RecipeIdeasView(options: recipes, profile: profile, mood: mood, weather: weather,
                                            recovery: recovery, cook: cook, skip: skip, start: startCooking,
                                            save: bookmark, swap: swap, available: recipeStock)
                        }
                        if errorMessage != nil || recipes?.isEmpty == true {
                            Button {
                                Task { await loadRecipes() }
                            } label: {
                                Label("Refresh recipes", fridgeIcon: .kitRegenerate)
                            }
                            .buttonStyle(KitButtonStyle(variant: .soft, tone: .discovery))
                        }
                    }
                    if let errorMessage { KitAlert(message: errorMessage) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(DS.screenPadding)
            }
            .id(update == nil ? recipes?.first?.recipe.key : nil)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if canUseAssistant && !isWorking, let update, !saved {
                    reviewActions(update)
                } else if canUseAssistant && !isWorking, update == nil, let recipe = recipes?.first?.recipe {
                    dinnerActions(recipe)
                } else if canUseAssistant && !isWorking && mode == .scan && (update == nil || saved) {
                    composer
                }
            }
        }
    }

    private func generation(_ activity: Activity) -> some View {
        VStack(spacing: 16) {
            FridgeMark(image: mode.generationMascot, looping: true).frame(height: 144)
            KitLoading(label: activity.label, kind: .generation)
                .accessibilityIdentifier("assistantGenerating")
            Group {
                switch mode {
                case .recipes: Text("You'll review the ingredients before anything leaves your fridge.")
                case .plate: Text("You'll be able to check portions before logging this meal.")
                case .scan: Text("You'll be able to check each item before adding it.")
                case .ask: EmptyView()
                }
            }
            .font(FridgeType.detail)
            .foregroundStyle(Palette.muted)
            .frame(maxWidth: 280)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private var signIn: some View {
        VStack(alignment: .leading, spacing: 16) {
            if mode == .plate {
                assistantHeading("What was on your plate?")
                Text("Wherearound AI matches your plate to available groceries. Review portions before logging. Fridgely calculates nutrition for known matches. Saving a photo is optional.")
            } else if mode == .recipes {
                assistantHeading("Cook what you have.")
                Text("I'll look for meals that use what's expiring first. You decide when to take ingredients out of your fridge.")
            } else if chatting {
                assistantHeading("Let's talk about your kitchen.")
                Text("Your message is ready. Connect to send it and get a reply based on your profile and fridge.")
            } else {
                assistantHeading("What's in your fridge?")
                Text("Take a photo or choose one from your library. Review the groceries before adding them.")
            }
            #if IPHONE_PREVIEW
            Text("Wherearound AI is unavailable in this test.")
                .font(FridgeType.detail).foregroundStyle(Palette.muted)
            #else
            Text("Continue with Apple to use the assistant. Wherearound AI processes your chat and saved preferences or the photo you choose. Workout data stays on this iPhone.")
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
            .frame(height: DS.ctaHeight)
            .disabled(isWorking)
            #endif
            if let activity { KitLoading(label: activity.label) }
            SampleFridgeButton()
            Button("Add manually") { adding = true }.buttonStyle(KitButtonStyle(variant: .ghost))
        }
    }

    private func assistantHeading(_ title: LocalizedStringKey) -> some View {
        HStack(spacing: DS.itemSpacing) {
            FridgeMark(image: mode.accessMascot)
                .frame(width: 76, height: 76)
            Text(title).fridgeHeading(FridgeType.heading)
        }
    }

    private var chat: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.sectionSpacing) {
                if let archiveFailure { KitAlert(message: archiveFailure) }
                ChatTranscript(profile: profile, history: history, pending: pendingQuestion, latestResult: output?.text, animatedTurn: animatedTurn) {
                    replyTask?.cancel()
                }
                if let update, !isWorking {
                    changes(update).id("review")
                }
                if let errorMessage { KitAlert(message: errorMessage) }
            }
            .padding(.horizontal, DS.screenPadding)
            .padding(.top, DS.inset)
            .padding(.bottom, DS.cardPadding)
        }
        .id(conversationID)
        .scrollPosition($chatPosition)
        .onChange(of: pendingQuestion) {
            withAnimation(chatMotion ? .smooth(duration: 0.32) : nil) {
                if pendingQuestion == nil, update != nil, !saved {
                    chatPosition.scrollTo(id: "review", anchor: .top)
                } else {
                    chatPosition.scrollTo(edge: .bottom)
                }
            }
        }
        .onChange(of: typing) { if typing { chatPosition.scrollTo(edge: .bottom) } }
        .onChange(of: errorMessage) { if errorMessage != nil { chatPosition.scrollTo(edge: .bottom) } }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let update, !saved, !isWorking {
                reviewActions(update)
            } else {
                composer
            }
        }
    }

    private var composer: some View {
        let tooLong = message.utf16.count > 1000
        return VStack(alignment: .trailing, spacing: 8) {
            if tooLong {
                KitAlert(message: "Use 1,000 characters or fewer.")
            }
            HStack(alignment: .bottom, spacing: 4) {
                Button {
                    typing = false
                    if chatting {
                        photoOptions = true
                    } else {
                        update = nil
                        saved = false
                    }
                } label: {
                    FridgeIcon(.kitCamera, size: 24)
                }
                .buttonStyle(KitButtonStyle(variant: .ghost, uniform: true))
                .accessibilityLabel("Scan fridge")
                TextField("Message Wherearound AI", text: $message, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(FridgeType.body)
                    .foregroundStyle(Palette.ink)
                    .focused($typing)
                    .lineLimit(1...5)
                    .padding(.vertical, 10)
                    .frame(minHeight: KitToken.control)
                    .accessibilityIdentifier("chatMessage")
                Button {
                    Task { await ask() }
                } label: {
                    FridgeIcon(.kitArrowUpLg, size: 24)
                }
                .buttonStyle(KitButtonStyle(variant: .solid, uniform: true, loading: isWorking))
                .phaseAnimator([1.0, 0.78, 1.08], trigger: pendingQuestion != nil && chatMotion) { button, scale in
                    button.scaleEffect(scale)
                } animation: { _ in .spring(duration: 0.16, bounce: 0.15) }
                .accessibilityLabel(isWorking ? "Sending" : "Send")
                .accessibilityIdentifier("sendChat")
                .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || tooLong)
            }
            .padding(6)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: KitToken.radius4XL))
            .overlay {
                RoundedRectangle(cornerRadius: KitToken.radius4XL)
                    .strokeBorder(tooLong ? Palette.cherry : Palette.ink.opacity(typing ? 0.3 : 0.1), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
        }
        .disabled(isWorking)
        .padding(.horizontal, DS.screenPadding)
        .padding(.vertical, 12)
        .background(.thinMaterial)
    }

    private func changes(_ batch: AssistantUpdate) -> some View {
        VStack(alignment: .leading, spacing: DS.itemSpacing) {
            Label(saved ? (mode == .plate ? "Plate logged" : "Fridge updated") : "Review changes", fridgeIcon: saved ? .kitCheckCircle : .kitEdit, size: 26)
                .fridgeHeading(FridgeType.heading)
            if mode == .plate, let plate, let macros = NutritionEstimate.from(plate.ingredients) { MacroLabel(macros: macros) }
            if saved, mode == .recipes {
                let rescued = batch.edits.compactMap { edit -> String? in
                    guard let expiry = edit.before?.expiresAt, expiry >= .now, expiry.timeIntervalSinceNow <= 48 * 3600 else { return nil }
                    return edit.before?.food.name
                }
                if !rescued.isEmpty {
                    Label("Used just in time: \(rescued.joined(separator: ", "))", fridgeIcon: .kitSparkles)
                        .font(FridgeType.label).foregroundStyle(Palette.cherry)
                }
            }
            ForEach(batch.edits.indices, id: \.self) { index in
                let edit = batch.edits[index]
                if !saved || !skipped.contains(edit.id) {
                    Button {
                        toggleEdit(edit.id)
                    } label: {
                        HStack(spacing: DS.itemSpacing) {
                            let food = edit.after?.food ?? edit.before?.food
                            FridgeIcon(GroceryIcon.image(for: food?.name ?? "", category: food?.category), size: 32)
                            VStack(alignment: .leading, spacing: 3) {
                                GroceryLine {
                                    Text(food?.name ?? "").font(FridgeType.label)
                                } amount: {
                                    Text(changeLabel(edit)).font(FridgeType.detail)
                                }
                                if batch.source == .scanIn, let concern = edit.after?.shelf.produceConcern {
                                    Text(concern.reason).font(FridgeType.caption).foregroundStyle(Palette.amber)
                                }
                                if !saved, let twin = edit.possibleMatch {
                                    Text("Maybe your \(twin)? Tick to add as new").font(FridgeType.caption).foregroundStyle(Palette.amber)
                                }
                                if let date = dateLabel(edit) {
                                    Text(date).font(FridgeType.caption).foregroundStyle(Palette.muted)
                                }
                            }
                            if !saved {
                                KitCheckbox(checked: !skipped.contains(edit.id))
                            }
                        }
                        .padding(DS.cardPadding)
                        .foregroundStyle(Palette.ink)
                        .softSurface()
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(!saved && !skipped.contains(edit.id) ? .isSelected : [])
                    .disabled(saved)
                }
            }
            if batch.source == .scanIn, !saved, !batch.alreadyStocked.isEmpty {
                AlreadyStocked(names: batch.alreadyStocked)
            }
            if let settings = batch.settings {
                Text("My kitchen").font(FridgeType.label)
                ForEach(settings.summary, id: \.self) { line in
                    Text(verbatim: line)
                }
            }
            if batch.newHour != batch.oldHour {
                Label("Daily check-in: \(UserProfile.label(forHour: batch.newHour))", fridgeIcon: .kitClock)
            }
            if saved {
                Button { save(batch, undo: true) } label: {
                    Label("Undo changes", fridgeIcon: .kitUndo)
                }
                .buttonStyle(KitButtonStyle(variant: .soft))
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
                recordOutcome(.discarded)
                update = nil
                scanPreview = nil
                output = nil
                errorMessage = nil
            }.buttonStyle(KitButtonStyle(variant: .soft))
            Button { save(batch) } label: {
                Text("Apply changes").frame(maxWidth: .infinity)
            }
            .buttonStyle(KitButtonStyle())
            .disabled(skipped.count == batch.edits.count && batch.oldHour == batch.newHour && batch.settings == nil)
        }
        .padding(.horizontal, DS.screenPadding).padding(.vertical, 12).background(.regularMaterial)
    }

    private func dinnerActions(_ recipe: RecipeSuggestion) -> some View {
        let bookmarked = profile.memory.bookmarks.contains { $0.key == recipe.key }
        return FittingRow {
            HStack(spacing: DS.itemSpacing) {
                Button("Skip") { skip(recipe) }.buttonStyle(KitButtonStyle(variant: .ghost))
                Button { bookmark(recipe) } label: {
                    Label(bookmarked ? "Saved" : "Save", fridgeIcon: bookmarked ? .kitCheckCircle : .kitSparkles)
                        .frame(minHeight: 44)
                }.buttonStyle(KitButtonStyle(variant: .soft)).accessibilityLabel("Save recipe")
            }
            Button(action: startCooking) {
                Text("Cook mode").frame(maxWidth: .infinity)
            }.buttonStyle(KitButtonStyle())
        }
        .font(FridgeType.label)
        .padding(.horizontal, DS.screenPadding).padding(.vertical, 12).background(.regularMaterial)
    }

    private func changeLabel(_ edit: AssistantUpdate.Edit) -> String {
        guard let after = edit.after else { return "Remove from fridge" }
        if edit.before != nil, after.shelf.produceConcern != nil, edit.before?.batch == after.batch, edit.activity.isEmpty {
            return "Check only"
        }
        let amount = after.food.amount
        return edit.before.map { "\($0.food.amount.isEmpty ? "1" : $0.food.amount) to \(amount.isEmpty ? "1" : amount)" } ?? "Add \(amount.isEmpty ? "1" : amount)"
    }

    private func dateLabel(_ edit: AssistantUpdate.Edit) -> String? {
        guard let after = edit.after else { return nil }
        guard let date = after.expiresAt else { return "No expiry date" }
        if after.batch.labelExpiryDate != nil {
            return "Expires \(date.formatted(date: .abbreviated, time: .omitted))"
        }
        let estimate = ExpiryText.relative(date, estimated: true)
        return after.batch.fruitCheck.map { "\($0)\n\(estimate)" } ?? estimate
    }

    private func detail(_ edit: AssistantUpdate.Edit) -> String {
        [changeLabel(edit), dateLabel(edit)].compactMap { $0 }.joined(separator: " - ")
    }

    #if !IPHONE_PREVIEW
    private func connect(_ identity: String) async {
        activity = .signIn
        defer { activity = nil }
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
    #endif

    private var chatStock: [FridgeItem] {
        items.filter { $0.frozenAt == nil && !$0.reserved && $0.claimedBy == nil }
    }

    private func ask(photo: Data? = nil) async {
        guard !isWorking else { return }
        typing = false
        errorMessage = nil
        let question = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if photo == nil {
            guard !question.isEmpty, question.utf16.count <= 1000 else { return }
            guard canUseAssistant else {
                requestingChatAccess = true
                return
            }
            pendingQuestion = question
            message = ""
            persistChats()
            Haptics.tap()
        }
        if let photo {
            answer = ""
            output = nil
            scanPreview = UIImage(data: photo)
            scanStage = .scanning
        }
        activity = photo == nil ? .reply : .scan
        defer {
            activity = nil
            if scanStage == .scanning {
                scanStage = nil
                scanPreview = nil
            }
            if errorMessage != nil, let pendingQuestion { message = pendingQuestion }
            pendingQuestion = nil
            if photo == nil { persistChats() }
        }
        let stock = photo == nil ? chatStock : items.filter { $0.frozenAt == nil }
        let original = stock.map(AssistantUpdate.Snapshot.init)
        let hour = profile.checkinHour
        let kitchen = profile.kitchen
        do {
            let consent = try AIConsent(profile)
            let plan: AssistantPlan
            if let photo {
                plan = try await APIClient.shared.scan(photo: photo, inventory: original.map(\.food), consent: consent, checkFridge: true)
            } else {
                let input = ChatRequest(message: question, history: history, user: profile, inventory: original.map(\.food),
                                        expired: stock.indices.filter { stock[$0].freshness == .expired }, energy: energy)
                let task = Task { try await APIClient.shared.chat(input, consent: consent) }
                replyTask = task
                defer { replyTask = nil }
                do {
                    plan = try await task.value
                } catch {
                    guard task.isCancelled else { throw error }
                    message = question
                    return
                }
                if task.isCancelled {
                    message = question
                    return
                }
            }
            guard !needsConsent else { throw APIError.permissionRequired }
            if photo != nil, plan.fridgeDetected == false {
                scanStage = .missed
                output = ("scan", plan.message)
                Haptics.notify(.warning)
                return
            }
            let batch = try AssistantUpdate(plan, original: original, hour: hour, smartTiming: kitchen.smartTiming,
                                            kitchen: photo == nil ? kitchen : nil,
                                            source: photo == nil ? .manualScrub : .scanIn)
            // A possible repeat under another name waits for the person to tick it.
            skipped = Set(batch.edits.filter { $0.possibleMatch != nil }.map(\.id))
            saved = false
            update = batch.isEmpty ? nil : batch
            if photo == nil {
                animatedTurn = history.count
                history.append(ChatTurn(question: question, answer: plan.message))
            } else {
                // Older Workers cannot distinguish a repeat scan from an unrelated image.
                withAnimation(chatMotion ? .easeInOut(duration: 0.25) : nil) {
                    scanStage = batch.edits.isEmpty && !batch.alreadyStocked.isEmpty ? .stocked(batch.alreadyStocked)
                        : plan.fridgeDetected == nil && batch.isEmpty ? .unconfirmed : .matched(batch.edits.count)
                }
                Haptics.notify(scanStage == .unconfirmed ? .warning : .success)
            }
            let details = batch.edits.map { edit in
                let name = edit.after?.food.name ?? edit.before?.food.name ?? ""
                return "\(name): \(detail(edit))"
            }
            let stocked = batch.alreadyStocked.isEmpty ? [] : ["Already in your fridge: " + batch.alreadyStocked.joined(separator: ", ")]
            output = (photo == nil ? "answer" : "scan", ([plan.message] + details + stocked + (batch.settings?.summary ?? [])).joined(separator: "\n"))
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
        activity = .plate
        errorMessage = nil
        defer { activity = nil }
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
                plate = estimate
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
                .kitSlider()
                .accessibilityLabel("Maximum cooking time")
                .onChange(of: maxMinutes) { Haptics.tick() }
                Picker("Focus", selection: $focus) {
                    Text("Usual").tag(nil as String?)
                    Text("More protein").tag("More protein" as String?)
                    Text("Lighter").tag("Lighter" as String?)
                }.kitSelectControl()
                    .onChange(of: focus) { Task { await loadRecipes() } }
                Button("Reset remix") {
                    swaps.removeAll()
                    maxMinutes = nil
                    if focus == nil { Task { await loadRecipes() } } else { focus = nil }
                }.buttonStyle(KitButtonStyle(variant: .ghost))
            }.padding(.top, 12)
        }.font(FridgeType.label)
    }

    private func swap(_ old: String, _ new: String) {
        swaps[old] = new
        Task { await loadRecipes() }
    }

    private func loadRecipes() async {
        guard !isWorking else { return }
        activity = .prepareRecipes
        errorMessage = nil
        recipes = nil
        defer { activity = nil }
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
            activity = .generateRecipes
            let ideas = try await APIClient.shared.recipes(inventory: stock, kitchen: brief, consent: AIConsent(profile))
            let matches = KitchenStore.shared.matches(ideas, items: recipeStock, servings: kitchen.people)
            let ranked = ideas.filter { recipe in
                kitchen.permits(recipe) && recipe.minutes <= (maxMinutes ?? 360) &&
                    Set(recipe.ingredients.map(\.index)).isSuperset(of: brief.required)
            }.sorted { lhs, rhs in
                let left = matches.first { $0.id == lhs.key }?.rescueScore ?? 0
                let right = matches.first { $0.id == rhs.key }?.rescueScore ?? 0
                return left == right ? brief.rank(lhs, recovery: recovery) > brief.rank(rhs, recovery: recovery) : left > right
            }
            // Skip an idea that can't be deducted from stock instead of discarding every idea.
            let options = ranked.compactMap { recipe in
                (try? AssistantUpdate(recipe: recipe, original: original, hour: profile.checkinHour))
                    .map { RecipeIdeasView.Option(recipe: recipe, batch: $0) }
            }
            if options.isEmpty && !ideas.isEmpty { throw APIError.http(422) }
            recipes = Array(options.prefix(3))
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

    private func recordOutcome(_ outcome: ChatTurn.Outcome) {
        guard let last = history.indices.last else { return }
        history[last].outcome = outcome
        persistChats()
    }

    private func save(_ batch: AssistantUpdate, undo: Bool = false) {
        do {
            try KitchenStore.shared.dispatch(.review(batch, excluding: skipped, undo: undo), in: context)
            scanPreview = nil
            errorMessage = nil
            saved = !undo
            recordOutcome(undo ? .undone : skipped.isEmpty ? .applied : .partial)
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
