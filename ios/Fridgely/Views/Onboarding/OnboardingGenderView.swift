import SwiftUI

struct OnboardingGenderView: View {
    @EnvironmentObject private var intro: TourIntro
    @Binding var gender: Gender?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        OnboardingPage(prompt: .gender) {
            GroceryArt(mascot: gender?.onboardingMascot ?? .fridgeHug)
        } accessory: {
            VStack(spacing: 10) {
                ForEach(Gender.allCases) { option in
                    let selected = gender == option
                    Button {
                        intro.respond(option.rawValue, in: .profile)
                        withAnimation(reduceMotion ? nil : .snappy) { gender = option }
                    } label: {
                        HStack {
                            Text(option.label)
                                .font(selected ? FridgeType.label : FridgeType.body)
                                .multilineTextAlignment(.leading)
                            Spacer()
                            KitRadio(selected: selected)
                        }
                        .padding(.horizontal, DS.screenPadding)
                        .padding(.vertical, 12)
                        .frame(minHeight: 56)
                        .foregroundStyle(TourType.ink)
                        .softSurface(fill: selected ? Palette.lilac : Palette.surface)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(KitPressStyle())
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
