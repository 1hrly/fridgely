import AuthenticationServices
import SwiftData
import SwiftUI

struct AssistantView: View {
    enum Mode: String, Identifiable {
        case ask, scan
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
    @State private var skipped = Set<String>()
    @State private var saved = false
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !signedIn {
                        signIn
                    } else if isWorking {
                        VStack(spacing: 8) {
                            FridgeMark(image: .fridgeScout).frame(height: 110)
                            ProgressView("Checking your fridge...")
                        }
                        .frame(maxWidth: .infinity)
                    } else if let update {
                        changes(update)
                    } else if !answer.isEmpty {
                        Text(answer).textSelection(.enabled)
                    } else {
                        suggestions
                    }
                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.circle")
                            .font(.callout)
                            .foregroundStyle(.red)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom) {
                if signedIn && (update == nil || saved) { composer }
            }
            .navigationTitle("Ask Fridgely")
            .navigationBarTitleDisplayMode(.inline)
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
        }
    }

    private func openCameraIfNeeded() {
        guard signedIn, mode == .scan, !openedCamera else { return }
        openedCamera = true
        isScanning = true
    }

    private var signIn: some View {
        VStack(alignment: .leading, spacing: 16) {
            assistantHeading("Tell me what changed.")
            Text("Try \"I bought six eggs and used two.\" I'll update your fridge and keep the count for you.")
            Text("Continue with Apple to use the assistant. Mistral processes your message and grocery list or the photo you choose. Photo results are yours to review before saving.")
                .font(.callout).foregroundStyle(.secondary)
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
            FridgeMark(image: mode == .scan ? .fridgeCamera : .fridgeAssistant)
                .frame(width: 76, height: 76)
            Text(title).font(.system(.title2, design: .rounded, weight: .bold))
        }
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 12) {
            assistantHeading("What changed in your fridge?")
            Text("Tell me what you bought or used, or ask for a meal idea.").foregroundStyle(.secondary)
            ForEach(["I bought 6 eggs. They expire tomorrow.", "What should I use first?", "Move my check-in to 7 PM."], id: \.self) { example in
                Button {
                    message = example
                    typing = true
                } label: {
                    HStack {
                        Text(example).multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "arrow.up.left").foregroundStyle(Color.accentColor)
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 12) {
            Button("Scan fridge", systemImage: "camera.fill") {
                typing = false
                isScanning = true
            }
            .labelStyle(.iconOnly)
            .frame(width: 44, height: 44)
            TextField("Ask or update your fridge", text: $message, axis: .vertical)
                .focused($typing)
                .lineLimit(1...5)
                .padding(.vertical, 12)
            Button {
                Task { await ask() }
            } label: {
                Image(systemName: "arrow.up.circle.fill").font(.largeTitle).frame(width: 44, height: 44)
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
            Label(saved ? "Fridge updated" : "Review changes", systemImage: saved ? "checkmark.circle.fill" : "checklist")
                .font(.title2.bold())
            ForEach(batch.edits) { edit in
                if !saved || !skipped.contains(edit.id) {
                    Button {
                        if !skipped.insert(edit.id).inserted { skipped.remove(edit.id) }
                    } label: {
                        HStack(spacing: 12) {
                            if !saved {
                                Image(systemName: skipped.contains(edit.id) ? "circle" : "checkmark.circle.fill")
                                    .foregroundStyle(Color.accentColor)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(edit.after?.food.name ?? edit.before?.food.name ?? "").font(.headline)
                                Text(detail(edit)).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(14)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .disabled(saved)
                }
            }
            if batch.newHour != batch.oldHour {
                Label("Daily check-in: \(UserProfile.label(forHour: batch.newHour))", systemImage: "clock")
            }
            if saved {
                Button("Undo changes", systemImage: "arrow.uturn.backward") { save(batch, undo: true) }
            } else {
                Button("Apply changes") { save(batch) }
                    .buttonStyle(.borderedProminent)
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
