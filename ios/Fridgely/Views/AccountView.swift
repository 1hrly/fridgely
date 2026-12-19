import AuthenticationServices
import SwiftData
import SwiftUI

@MainActor enum Account {
    static let deletedNotice = "fridgely.accountDeleted"

    static func disconnect() {
        guard !ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return }
        KeychainStore.set(nil, for: APIClient.assistantKey)
        KeychainStore.set(nil, for: APIClient.tokenKey)
        Household.shared.disconnect()
    }

    static func reset(_ profile: UserProfile, in context: ModelContext) throws {
        do {
            for item in try context.fetch(FetchDescriptor<FridgeItem>()) { context.delete(item) }
            for meal in try context.fetch(FetchDescriptor<MealEntry>()) { context.delete(meal) }
            context.delete(profile)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        disconnect()
    }
}

struct AccountView: View {
    let profile: UserProfile
    @Environment(\.modelContext) private var context
    @State private var verifying = false
    @State private var identity: String?
    @State private var working = false
    @State private var failure: String?
    @AppStorage(Account.deletedNotice) private var deleted = false

    var body: some View {
        List {
            Section {
                Text("Your local fridge works without an account. Use the same Apple Account you used for the assistant or Shared kitchen to delete your Fridgely account.")
                Link("Privacy Policy", destination: FridgelyLinks.privacy)
            }
            Section {
                Text("Deletion permanently removes your membership, shared posts, linked reports, cloud inventory and stored scans. It also clears this iPhone's profile, groceries, diary, meal photos and saved recipes. Other devices may still have local copies.")
                if working {
                    ProgressView("Deleting account...")
                } else if verifying {
                    Text("Verify with Apple, then confirm deletion. Nothing is deleted by signing in.").font(FridgeType.detail)
                    SignInWithAppleButton(.continue) { _ in } onCompletion: { result in
                        guard let auth = try? result.get(), let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                              let data = credential.identityToken, let token = String(data: data, encoding: .utf8) else {
                            failure = "Verification didn't finish. Nothing was deleted."
                            return
                        }
                        identity = token
                    }
                    .signInWithAppleButtonStyle(.black).frame(height: 50)
                    .disabled(ProcessInfo.processInfo.arguments.contains("-uiTesting"))
                    Button("Cancel", role: .cancel) { verifying = false }
                } else {
                    Button("Delete Account", role: .destructive) { verifying = true }
                }
                if let failure { Text(failure).foregroundStyle(Palette.cherry) }
            }
            Link("Contact Support", destination: FridgelyLinks.support)
        }
        .fridgeBackground(hour: 12, framing: .list)
        .fridgeNavigationTitle(Text("Account"))
        .navigationBarBackButtonHidden(working)
        .interactiveDismissDisabled(working)
        .confirmationDialog("Permanently delete your Fridgely account and this iPhone's data?",
                            isPresented: Binding(get: { identity != nil }, set: { if !$0 { identity = nil } }),
                            titleVisibility: .visible, presenting: identity) { token in
            Button("Delete Account", role: .destructive) { Task { await delete(token) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func delete(_ token: String) async {
        guard !working else { return }
        failure = nil
        working = true
        defer { working = false }
        do {
            try await APIClient.shared.deleteAccount(identityToken: token)
        } catch {
            failure = "Couldn't confirm deletion. Your local data was kept. Verify with Apple and retry."
            return
        }
        do {
            try Account.reset(profile, in: context)
            deleted = true
        } catch {
            Account.disconnect()
            failure = "Cloud account deleted. Use Profile > Delete Profile to retry local removal. Stop using Fridgely in Settings > Apple Account > Sign in with Apple."
        }
    }
}
