import SwiftUI

struct OnboardingNotificationsView: View {
    let checkinHour: Int

    var body: some View {
        OnboardingPage(
            title: "Answer in one tap",
            message: "Choose whether Fridgely can send a check-in when food is about to expire."
        ) {
            GroceryArt(mascot: .fridgeBell)
        } accessory: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Fridgely", systemImage: "bell.fill")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                    Spacer()
                    Text(UserProfile.label(forHour: checkinHour))
                        .font(.subheadline)
                        .foregroundStyle(Setup.muted)
                }
                Text("Your strawberries expire today. Do you still have them?")
                Divider()
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { actions }
                    VStack(alignment: .leading) { actions }
                }
                .font(.subheadline.bold())
                .foregroundStyle(Setup.green)
            }
            .padding(20)
            .setupSurface()
            .accessibilityElement(children: .combine)
            .accessibilityHint("Example notification")
        }
    }

    @ViewBuilder private var actions: some View {
        Text("Used")
        Text("Still have it")
        Text("Tossed")
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .notifications)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
