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
                mascot: gender?.onboardingMascot ?? .fridgeHug,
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
                                .font(selected ? FridgeType.label : FridgeType.body)
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Circle()
                                .strokeBorder(selected ? Palette.violetFill : KitToken.gray500, lineWidth: selected ? 5 : 1)
                                .frame(width: 18, height: 18)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .frame(minHeight: 56)
                        .foregroundStyle(Palette.ink)
                        .softSurface(fill: selected ? Palette.lilac : Palette.surface)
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
