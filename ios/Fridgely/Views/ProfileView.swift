import SwiftData
import SwiftUI

struct ProfileView: View {
    @Bindable var profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage(Haptics.preferenceKey) private var hapticsEnabled = true
    @State private var isConfirmingReset = false
    @State private var saveFailed = false
    #if IPHONE_PREVIEW || DEBUG
    @State private var replaying = false
    #endif

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        FridgeMark(image: profile.gender.mascot)
                            .frame(width: 134, height: 134)
                            .overlay(alignment: .bottomTrailing) {
                                Text(profile.initials)
                                    .font(FridgeType.medium(14, relativeTo: .subheadline))
                                    .foregroundStyle(Palette.surface)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.65)
                                    .frame(width: 38, height: 38)
                                    .background(Palette.cherry, in: Circle())
                                    .accessibilityHidden(true)
                            }
                        Text(profile.name.isEmpty ? "My profile" : profile.name)
                            .fridgeHeading(FridgeType.heading)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                Section {
                    NavigationLink {
                        KitchenSettingsView(profile: profile)
                    } label: {
                        Label("My kitchen", fridgeIcon: .iconRecipes)
                    }
                    NavigationLink {
                        SavedMealsView(profile: profile)
                    } label: {
                        Label("Saved recipes", fridgeIcon: .iconStars)
                    }
                    #if !IPHONE_PREVIEW
                    NavigationLink { HouseholdView() } label: {
                        Label("Shared kitchen", fridgeIcon: .iconPerson)
                    }
                    #endif
                    if profile.age > 0 {
                        LabeledContent("Age", value: "\(profile.age)")
                        LabeledContent("Gender", value: profile.gender.label)
                    }
                    LabeledContent("Daily check-in", value: profile.checkinTimeLabel)
                    LabeledContent("Member since", value: profile.createdAt.formatted(date: .abbreviated, time: .omitted))
                    #if IPHONE_PREVIEW
                    if let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
                        LabeledContent("Offline preview", value: "Build \(build)")
                    }
                    #endif
                }
                Section {
                    Toggle(isOn: $hapticsEnabled) {
                        Label("App haptics", fridgeIcon: .iconHaptics, size: 26)
                    }
                    .tint(Palette.violetFill)
                    #if IPHONE_PREVIEW || DEBUG
                    Button {
                        Haptics.tap()
                        replaying = true
                    } label: {
                        Label("Replay onboarding", fridgeIcon: .iconReplay, size: 26)
                    }
                    .fullScreenCover(isPresented: $replaying) {
                        QuickSetupView(replay: true)
                    }
                    #endif
                }
                Section {
                    #if !IPHONE_PREVIEW
                    NavigationLink { AccountView(profile: profile) } label: {
                        Label("Account", fridgeIcon: .iconPerson)
                    }
                    if profile.aiConsentVersion == AIConsent.version {
                        Button("Turn off AI processing") {
                            profile.aiConsentVersion = 0
                            do { try modelContext.save() }
                            catch { saveFailed = true }
                        }
                    } else {
                        Text("AI processing is off. We'll ask before sharing anything with Mistral AI.")
                            .font(FridgeType.detail)
                    }
                    #endif
                    Link("Privacy Policy", destination: FridgelyLinks.privacy)
                    Link("Terms of Use (EULA)", destination: FridgelyLinks.terms)
                    Link("Contact Support", destination: FridgelyLinks.support)
                    SourcesButton()
                } header: { Text("Privacy and support") }
                Section {
                    Button("Delete Profile", role: .destructive) { isConfirmingReset = true }
                } footer: {
                    Text("Removes your profile, groceries, meal diary and saved meal photos from this iPhone and restarts setup.")
                    #if !IPHONE_PREVIEW
                    Text("This doesn't delete your online account. For both, choose Account > Delete Account.")
                    #endif
                }
            }
            .fridgeBackground(hour: profile.checkinHour)
            .fridgeNavigationTitle(Text("Profile"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Delete your profile?", isPresented: $isConfirmingReset, titleVisibility: .visible) {
                Button("Delete Profile", role: .destructive) {
                    do { try Account.reset(profile, in: modelContext); dismiss() }
                    catch { saveFailed = true }
                }
            }
            .alert("Couldn't save the change. Please try again.", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            }
        }
    }
}

#if DEBUG
#Preview {
    ProfileView(profile: PreviewData.profile)
        .modelContainer(PreviewData.container)
}
#endif
