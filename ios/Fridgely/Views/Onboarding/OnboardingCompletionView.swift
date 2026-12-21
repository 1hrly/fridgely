import SwiftUI

struct OnboardingCompletionView: View {
    @EnvironmentObject private var intro: TourIntro
    @State private var editing = false
    let name: String
    let age: Int
    let gender: Gender
    let checkinHour: Int
    @Binding var kitchen: Kitchen
    let replay: Bool

    private var mealSummary: String {
        let diet = kitchen.diet == .any ? "" : " " + kitchen.diet.rawValue.lowercased()
        return "\(kitchen.goal.rawValue)\(diet) meals for \(kitchen.people). You can adjust your preferences in My kitchen."
    }

    var body: some View {
        OnboardingPage(prompt: .done(replay: replay), personalizedTitle: "You're all set, \(name)!") {
            KitchenArt(kitchen: kitchen, scene: .done)
        } accessory: {
            VStack(alignment: .leading, spacing: DS.itemSpacing) {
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
                Text(mealSummary)
                    .font(FridgeType.detail)
                    .foregroundStyle(TourType.ink)
                Divider()
                DisclosureGroup(isExpanded: $editing) {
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
                .onChange(of: editing) { intro.respond(editing ? "review" : "close", in: .routine) }
            }
            .padding(DS.cardPadding)
            .foregroundStyle(TourType.ink)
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
