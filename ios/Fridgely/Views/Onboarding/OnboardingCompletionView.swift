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
                            .font(.system(.title2, design: .rounded, weight: .heavy))
                        Text("\(age) years old, \(gender.label)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.largeTitle)
                        .foregroundStyle(Setup.lime)
                        .accessibilityHidden(true)
                }
                Rectangle()
                    .stroke(style: StrokeStyle(lineWidth: 1, dash: [5, 6]))
                    .frame(height: 1)
                    .foregroundStyle(.white.opacity(0.3))
                LabeledContent {
                    Text(UserProfile.label(forHour: checkinHour))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(Setup.lime)
                } label: {
                    Label("Daily check-in", systemImage: "clock")
                        .font(.subheadline.weight(.medium))
                }
            }
            .padding(22)
            .foregroundStyle(.white)
            .background(LinearGradient(colors: [Setup.green, Setup.ink], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 28))
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .done)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
