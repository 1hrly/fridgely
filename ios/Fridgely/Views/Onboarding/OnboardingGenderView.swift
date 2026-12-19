import SwiftUI

struct OnboardingGenderView: View {
    @Binding var gender: Gender?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        OnboardingPage(
            title: "What's your gender?",
            message: "This is just for your profile. It's fine to keep it private.",
            artHeight: 160
        ) {
            GroceryArt(
                mascot: gender?.mascot ?? .fridgeHug,
                enteringFrom: gender == .female || gender == .nonBinary ? .leading : .trailing
            )
        } accessory: {
            VStack(spacing: 10) {
                ForEach(Gender.allCases) { option in
                    let selected = gender == option
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy) { gender = option }
                    } label: {
                        HStack {
                            Text(option.label)
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .font(.title2)
                                .foregroundStyle(selected ? Setup.lime : Setup.ink.opacity(0.26))
                                .contentTransition(.symbolEffect(.replace))
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .frame(minHeight: 56)
                        .foregroundStyle(selected ? .white : Setup.ink)
                        .background(selected ? Setup.ink : .white, in: RoundedRectangle(cornerRadius: 24))
                        .setupSurface()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SetupPressStyle())
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .onChange(of: gender) { Haptics.confirm() }
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .gender)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
