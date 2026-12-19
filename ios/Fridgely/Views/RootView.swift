import AuthenticationServices
import SwiftData
import SwiftUI

struct RootView: View {
    @State private var onboardingFinished = false
    @Query private var profiles: [UserProfile]
    @Environment(\.scenePhase) private var phase
    @AppStorage(Account.deletedNotice) private var deleted = false

    var body: some View {
        if let profile = profiles.first {
            DashboardView(profile: profile, catching: onboardingFinished)
                .onAppear { onboardingFinished = false }
                .transition(.opacity)
                #if !IPHONE_PREVIEW
                .onReceive(NotificationCenter.default.publisher(for: ASAuthorizationAppleIDProvider.credentialRevokedNotification)) { _ in
                    Account.disconnect()
                    profile.aiConsentVersion = 0
                }
                .task(id: phase == .active && Household.shared.signedIn) {
                    if phase == .active { await Household.shared.follow() }
                }
                #endif
        } else {
            OnboardingView(onFinish: { onboardingFinished = true })
                .transition(.opacity)
                .alert("Account deleted", isPresented: $deleted) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("To also revoke Apple access, open Settings > your name > Sign in with Apple > Fridgely and tap Delete.")
                }
        }
    }
}
