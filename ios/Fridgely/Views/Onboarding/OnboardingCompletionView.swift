import SwiftUI

struct OnboardingCompletionView: View {
    let name: String
    let age: Int
    let gender: Gender
    let checkinHour: Int
    @Binding var kitchen: Kitchen

    var body: some View {
        OnboardingPage(
            title: "You're all set, \(name)!",
            message: "Start with one thing in your fridge. We'll help you keep track of the rest."
        ) {
            GroceryArt(mascot: .fridgeChampion)
        } accessory: {
            VStack(alignment: .leading, spacing: DS.sectionSpacing) {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(name)
                            .font(FridgeType.heading)
                        Text("\(age) years old, \(gender.label)")
                            .font(FridgeType.detail)
                            .foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    FridgeIcon(.kitCheckCircle, size: 30)
                        .foregroundStyle(Palette.violetFill)
                }
                LabeledContent {
                    Text(UserProfile.label(forHour: checkinHour))
                        .font(FridgeType.label)
                        .foregroundStyle(Color.accentColor)
                } label: {
                    Label {
                        Text("Daily check-in")
                    } icon: {
                        FridgeIcon(.kitClock).foregroundStyle(Palette.violetFill)
                    }
                    .font(FridgeType.detail)
                }
                Divider()
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: DS.itemSpacing) {
                        KitchenPreferences(kitchen: $kitchen)
                        Text("Appliances").font(FridgeType.label)
                        KitchenAppliances(kitchen: $kitchen)
                        Text("You can change these anytime in Profile > My kitchen.")
                            .font(FridgeType.detail)
                            .foregroundStyle(Palette.muted)
                    }
                    .padding(.top, 14)
                } label: {
                    Label("Personalize my kitchen", fridgeIcon: .kitBookOpen)
                        .font(FridgeType.label)
                        .frame(minHeight: 44)
                }
                .tint(Palette.violetFill)
            }
            .padding(DS.cardPadding)
            .foregroundStyle(Palette.ink)
            .softSurface()
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .done)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
