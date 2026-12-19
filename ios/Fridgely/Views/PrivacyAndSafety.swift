import SwiftData
import SwiftUI

enum FridgelyLinks {
    static let privacy = APIClient.baseURL.appending(path: "privacy")
    static let support = APIClient.baseURL.appending(path: "support")
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}

struct AIConsentView: View {
    let profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                FridgeMark(image: .fridgeIncognito).frame(height: 118).frame(maxWidth: .infinity)
                Text("Share with Mistral AI?").fridgeHeading()
                Text("Fridgely sends requests through Cloudflare to Mistral AI, a third-party provider. What we share depends on the feature:")
                VStack(alignment: .leading, spacing: 10) {
                    Label("Fridge and plate photos", fridgeIcon: .iconCamera).cardCaption()
                    Text("Your chosen photo and local date help identify groceries, read visible dates or estimate a meal. Fridgely checks your grocery list for duplicates. Plate scans also share available groceries with Mistral to match ingredients.")
                }.card()
                VStack(alignment: .leading, spacing: 10) {
                    Label("Messages and recipes", fridgeIcon: .iconRecipes).cardCaption()
                    Text("We share your message, grocery names, amounts, dates and local date to answer questions or suggest changes. Recipes also use servings, diet, allergies and exclusions, preferences, equipment, pantry, usual portions and optional weather conditions.")
                }.card()
                Text("Workout data and voice commands stay on your iPhone. Turn off AI anytime in Profile. You can add groceries manually without sharing.")
                Link("Privacy Policy", destination: FridgelyLinks.privacy).font(FridgeType.label)
                if failed { Text("Couldn't save your choice. Please try again.").foregroundStyle(Palette.cherry) }
            }
            .font(FridgeType.detail)
            .padding(20)
        }
        .fridgeActionBar {
            Button {
                profile.aiConsentVersion = AIConsent.version
                do { try context.save() }
                catch {
                    profile.aiConsentVersion = 0
                    failed = true
                }
            } label: {
                Text("Allow & Continue").frame(maxWidth: .infinity)
            }.buttonStyle(PrimaryActionStyle())
            Button("Not Now", role: .cancel) { dismiss() }.frame(minHeight: 44)
        }
    }
}

struct SourcesButton: View {
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label("Sources & Methodology", fridgeIcon: .iconHelp, size: 20)
                .font(FridgeType.detail).foregroundStyle(Palette.blue).frame(minHeight: 44)
        }
        .buttonStyle(.borderless)
        .sheet(isPresented: $showing) { FoodSourcesView() }
    }
}

struct FreshnessNotice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Estimated Freshness").font(FridgeType.label)
            Text("Check the label and how the food was stored. Dates, photos, smell and appearance can't prove food is safe. When in doubt, throw it out.")
                .font(FridgeType.detail).foregroundStyle(Palette.muted)
            SourcesButton()
        }
    }
}

private struct FoodSourcesView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Estimated Freshness") {
                    Text("Dates come from your entries or a label the AI can read incorrectly. Soon means today through the next two days. Fresh also includes undated items. Neither is a safety rating.")
                    Text("Check the label, storage time and temperature. Harmful germs may have no smell or visible signs. Never taste food to test it. When in doubt, throw it out.")
                    Link("USDA FoodKeeper", destination: URL(string: "https://www.foodsafety.gov/keep-food-safe/foodkeeper-app")!)
                    Link("Safe cooking temperatures", destination: URL(string: "https://www.foodsafety.gov/food-safety-charts/safe-minimum-internal-temperatures")!)
                }
                Section("Nutrition") {
                    Text("Mistral AI estimates calories and macros per recipe serving or for the entire plate in a photo. The diary adds logged plates only. Portions and hidden ingredients can change totals. Compare with food labels or FoodData Central; these are not USDA calculations.")
                    Link("USDA FoodData Central", destination: URL(string: "https://fdc.nal.usda.gov/")!)
                    Text("Check ingredients and allergens yourself. Ask a healthcare professional before making medical or dietary decisions.")
                }
                Section("Fridge score") {
                    Text("Fridgely matches grocery names to food groups for your goal. Each group gets up to 100% for three estimated portions per person. The score averages those percentages, counting priority groups more often. It's a shopping aid, not a measure of your health or intake.")
                }
            }
            .fridgeBackground(hour: 12, framing: .list)
            .fridgeNavigationTitle(Text("Sources & Methodology"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
