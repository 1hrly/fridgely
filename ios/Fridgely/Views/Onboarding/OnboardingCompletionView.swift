import SwiftUI

struct OnboardingCompletionView: View {
    let name: String
    let age: Int
    let gender: Gender
    let checkinHour: Int

    var body: some View {
        OnboardingPage(
            title: "You're all set, \(name)!",
            message: "Start with one thing in your fridge. We'll help you keep track of the rest."
        ) {
            GroceryArt(mascot: .fridgeChampion)
        } accessory: {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(name)
                            .font(FridgeType.heading)
                        Text("\(age) years old, \(gender.label)")
                            .font(FridgeType.detail)
                            .foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
                LabeledContent {
                    Text(UserProfile.label(forHour: checkinHour))
                        .font(FridgeType.label)
                        .foregroundStyle(Color.accentColor)
                } label: {
                    Label("Daily check-in", systemImage: "clock")
                        .font(FridgeType.detail)
                }
            }
            .padding(22)
            .foregroundStyle(Palette.ink)
            .softSurface(highlighted: true)
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .done)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
