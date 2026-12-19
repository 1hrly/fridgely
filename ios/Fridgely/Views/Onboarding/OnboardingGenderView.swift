import SwiftUI

struct OnboardingGenderView: View {
    @Binding var gender: Gender?

    var body: some View {
        OnboardingPage(
            symbol: "figure.stand",
            title: "What's your gender?",
            message: "This helps us personalise your profile."
        ) {
            VStack(spacing: 10) {
                ForEach(Gender.allCases) { option in
                    Button {
                        gender = option
                    } label: {
                        HStack {
                            Text(option.label)
                            Spacer()
                            Image(systemName: gender == option ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(gender == option ? Color.accentColor : Color.secondary)
                        }
                        .padding()
                        .background(
                            gender == option ? Color.accentColor.opacity(0.15) : Color(.secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 14)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .gender)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
