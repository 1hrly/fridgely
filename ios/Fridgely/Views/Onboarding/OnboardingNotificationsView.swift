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
                    Label("Fridgely", fridgeIcon: .iconBell, size: 24)
                        .font(FridgeType.label)
                    Spacer()
                    Text(UserProfile.label(forHour: checkinHour))
                        .font(FridgeType.detail)
                        .foregroundStyle(Palette.muted)
                }
                Text("Your spinach expires tomorrow. Do you still have it?")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { actions }
                    VStack(alignment: .leading) { actions }
                }
                .font(FridgeType.medium(14, relativeTo: .subheadline))
                .foregroundStyle(Color.accentColor)
            }
            .padding(20)
            .softSurface()
            .accessibilityElement(children: .combine)
            .accessibilityHint("Example notification")
        }
    }

    @ViewBuilder private var actions: some View {
        ForEach(ExpiryReminder.Kind.divisible.actions, id: \.self) { action in
            Text(action.title)
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .notifications)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
