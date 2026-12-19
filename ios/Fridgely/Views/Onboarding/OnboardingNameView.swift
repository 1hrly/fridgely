import SwiftUI

struct OnboardingNameView: View {
    @Binding var name: String
    let onContinue: () -> Void
    @FocusState private var isNameFocused: Bool

    var body: some View {
        OnboardingPage(
            symbol: "person.fill",
            title: "What's your name?",
            message: "Let's set up your profile."
        ) {
            TextField("Your name", text: $name)
                .font(.title3)
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.continue)
                .focused($isNameFocused)
                .onSubmit(onContinue)
                .padding()
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
        }
        .onAppear { isNameFocused = true }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .name)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
