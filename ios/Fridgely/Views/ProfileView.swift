import SwiftData
import SwiftUI

struct ProfileView: View {
    @Bindable var profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage(Haptics.preferenceKey) private var hapticsEnabled = true
    @State private var isConfirmingReset = false
    @State private var saveFailed = false
    @State private var choosingAvatar = false
    #if IPHONE_PREVIEW || DEBUG
    @State private var replaying = false
    #endif

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: DS.itemSpacing) {
                        FridgeMark(image: profile.gender.profileMascot)
                            .frame(width: 134, height: 134)
                            .overlay(alignment: .bottomTrailing) {
                                Button { choosingAvatar = true } label: {
                                    ProfileAvatar(profile: profile, size: 48)
                                        .padding(3)
                                        .background(Palette.surface, in: Circle())
                                        .overlay(alignment: .topTrailing) {
                                            FridgeIcon(.kitEdit, size: 14)
                                                .foregroundStyle(.white)
                                                .padding(4)
                                                .background(Palette.violetFill, in: Circle())
                                                .offset(x: 4, y: -4)
                                        }
                                }
                                .buttonStyle(KitPressStyle())
                                .frame(minWidth: 44, minHeight: 44)
                                .accessibilityLabel("Change profile picture")
                            }
                        Text(profile.name.isEmpty ? "My profile" : profile.name)
                            .fridgeHeading(FridgeType.heading)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                Section {
                    Button { choosingAvatar = true } label: {
                        LabeledContent {
                            ProfileAvatar(profile: profile, size: 28)
                        } label: {
                            Label {
                                Text("Profile picture").foregroundStyle(Palette.ink)
                            } icon: {
                                FridgeIcon(.kitUser)
                            }
                        }
                    }
                    NavigationLink {
                        KitchenSettingsView(profile: profile)
                    } label: {
                        Label("My kitchen", fridgeIcon: .kitBookOpen)
                    }
                    NavigationLink {
                        SavedMealsView(profile: profile)
                    } label: {
                        Label("Saved recipes", fridgeIcon: .kitSparkles)
                    }
                    #if !IPHONE_PREVIEW
                    NavigationLink { HouseholdView() } label: {
                        Label("Shared kitchen", fridgeIcon: .kitUser)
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
                        LabeledContent("Tester preview", value: "Build \(build)")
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
                        Label("Replay onboarding", fridgeIcon: .kitArrowRotateCcw, size: 26)
                    }
                    .fullScreenCover(isPresented: $replaying) {
                        OnboardingView(replay: true)
                    }
                    #endif
                }
                Section {
                    #if !IPHONE_PREVIEW
                    NavigationLink { AccountView(profile: profile) } label: {
                        Label("Account", fridgeIcon: .kitUser)
                    }
                    #endif
                    if profile.aiConsentVersion == AIConsent.version {
                        Button("Turn off AI processing") {
                            profile.aiConsentVersion = 0
                            #if IPHONE_PREVIEW
                            Account.disconnect()
                            #endif
                            do { try modelContext.save() }
                            catch { saveFailed = true }
                        }
                    } else {
                        Text("AI processing is off. We'll ask before using AI.")
                            .font(FridgeType.detail)
                    }
                    Link("Privacy Policy", destination: FridgelyLinks.privacy).kitTextLink()
                    Link("Terms of Use (EULA)", destination: FridgelyLinks.terms).kitTextLink()
                    Link("Contact Support", destination: FridgelyLinks.support).kitTextLink()
                    SourcesButton()
                } header: { Text("Privacy and support") }
                Section {
                    Button("Delete Profile", role: .destructive) { isConfirmingReset = true }
                } footer: {
                    Text("Removes your profile, saved chats, groceries, meal diary and saved meal photos from this iPhone and restarts setup.")
                    #if !IPHONE_PREVIEW
                    Text("This doesn't delete your online account. For both, choose Account > Delete Account.")
                    #endif
                }
            }
            .fridgeBackground()
            .fridgeNavigationTitle(Text("Profile"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $choosingAvatar) {
                AvatarPicker(profile: profile)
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
