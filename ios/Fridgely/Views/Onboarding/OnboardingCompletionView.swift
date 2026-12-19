import SwiftUI

struct OnboardingCompletionView: View {
    let name: String
    let age: Int
    let gender: Gender
    let checkinHour: Int

    var body: some View {
        OnboardingPage(
            symbol: "checkmark.seal.fill",
            title: "You're all set, \(name)!",
            message: "Your profile is ready."
        ) {
            VStack(spacing: 0) {
                LabeledContent("Name", value: name)
                Divider().padding(.vertical, 10)
                LabeledContent("Age", value: "\(age)")
                Divider().padding(.vertical, 10)
                LabeledContent("Gender", value: gender.label)
                Divider().padding(.vertical, 10)
                LabeledContent("Daily check-in", value: UserProfile.label(forHour: checkinHour))
            }
            .padding()
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .done)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
