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
                FridgeMark(image: .fridgePrivacy).frame(height: 118).frame(maxWidth: .infinity)
                Text("Share with Wherearound AI?").fridgeHeading()
                Text("Wherearound AI sends requests through Cloudflare to a third-party AI provider for processing. What we share depends on the feature.")
                VStack(alignment: .leading, spacing: 10) {
                    Label("Fridge and plate photos", fridgeIcon: .kitCamera).cardCaption()
                    Text("Your chosen photo and local date help identify groceries, read visible dates or estimate a meal. Fridgely checks your grocery list for duplicates. Plate scans also share available groceries with Wherearound AI to match ingredients.")
                }.card()
                VStack(alignment: .leading, spacing: 10) {
                    Label("Messages and recipes", fridgeIcon: .kitBookOpen).cardCaption()
                    Text("Chats stay saved on this iPhone until you delete them or your profile. Each request shares your message, up to six recent exchanges, reply style, age and gender if provided, check-in time and reminder settings.")
                    Text("Chat and recipes use groceries, amounts, dates, servings, goals, diet, allergies and exclusions, equipment, pantry, cooking skill, tastes, usual portions and priority foods. Recipes can also use weather conditions.")
                }.card()
                Text("Workout data and voice commands stay on your iPhone. Turn off AI anytime in Profile. You can add groceries manually without sharing.")
                Link("Privacy Policy", destination: FridgelyLinks.privacy).font(FridgeType.label).kitTextLink()
                if failed { KitAlert(message: "Couldn't save your choice. Please try again.") }
            }
            .font(FridgeType.detail)
            .padding(DS.screenPadding)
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
            }.buttonStyle(KitButtonStyle())
            Button("Not Now", role: .cancel) { dismiss() }.buttonStyle(KitButtonStyle(variant: .ghost))
        }
    }
}

struct SourcesButton: View {
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label("Sources & Methodology", fridgeIcon: .kitHelp, size: 20)
                .font(FridgeType.detail).foregroundStyle(Palette.blue).frame(minHeight: 44)
        }
        .buttonStyle(KitButtonStyle(variant: .ghost))
        .sheet(isPresented: $showing) { FoodSourcesView() }
    }
}

struct FreshnessNotice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            KitAlert(message: "Check the label and how the food was stored. Dates, photos, smell and appearance can't prove food is safe. When in doubt, throw it out.",
                     tone: .warning, title: "Estimated Freshness")
            SourcesButton()
        }
    }
}

struct FoodSourcesView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Estimated Freshness") {
                    Text("Entered or scanned labels take priority. For undated groceries we estimate a date from storage time, zone, opening and visible ripeness, using the shortest time in USDA FSIS FoodKeeper data (public domain, CC0) for a fridge at 4 °C (40 °F). A warmer fridge shortens it. Soon means today through the next two days outside the freezer. Fresh includes undated items. Neither is a safety rating.")
                    Text("Whole fruit uses USDA FoodKeeper v128 ranges from the day added. We use the earliest day as a reminder. Ripeness cues can prompt an earlier check. The camera cannot measure temperature, prior storage or spoilage.")
                    Link("Banana pantry times · Texas HHS", destination: URL(string: "https://www.hhs.texas.gov/sites/default/files/documents/food-safety-tips.pdf")!).kitTextLink()
                    Link("Banana chilling · UC Davis", destination: URL(string: "https://postharvest.ucdavis.edu/produce-facts-sheets/banana")!).kitTextLink()
                    Text("Check the label, storage time and temperature. Harmful germs may have no smell or visible signs. Never taste food to test it. When in doubt, throw it out.")
                    Link("USDA FoodKeeper", destination: URL(string: "https://www.foodsafety.gov/keep-food-safe/foodkeeper-app")!).kitTextLink()
                    Link("Safe cooking temperatures", destination: URL(string: "https://www.foodsafety.gov/food-safety-charts/safe-minimum-internal-temperatures")!).kitTextLink()
                }
                Section("Nutrition") {
                    Text("Fridgely multiplies known portions by estimates per 100 g from a small built-in catalog. Recipe values are per serving. The diary counts logged plates only. The dashboard counts cooked and logged deductions. Unmatched foods are omitted. Compare with labels; these are not USDA calculations.")
                    Text("Rescued and wasted values use illustrative US prices for those same foods, not receipts or actual savings. Run-out estimates use your recorded pace.")
                    Link("USDA FoodData Central", destination: URL(string: "https://fdc.nal.usda.gov/")!).kitTextLink()
                    Text("Check ingredients and allergens yourself. Ask a healthcare professional before making medical or dietary decisions.")
                }
                Section("Fridge score") {
                    Text("Fridgely matches grocery names to food groups for your goal. Each group gets up to 100% for three estimated portions per person. The score averages those percentages, counting priority groups more often. It's a shopping aid, not a measure of your health or intake.")
                }
            }
            .fridgeBackground(framing: .list)
            .fridgeNavigationTitle(Text("Sources & Methodology"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
