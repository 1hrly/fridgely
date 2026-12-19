import SwiftUI

struct OnboardingAgeView: View {
    let name: String
    @Binding var age: Int

    var body: some View {
        OnboardingPage(
            symbol: "birthday.cake.fill",
            title: "How old are you?",
            message: "Nice to meet you, \(name)."
        ) {
            Picker("Age", selection: $age) {
                ForEach(13...100, id: \.self) { Text("\($0)").tag($0) }
            }
            .pickerStyle(.wheel)
            .frame(height: 130)
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .age)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
