import SwiftData
import SwiftUI

struct ProfileView: View {
    let profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage(Haptics.preferenceKey) private var hapticsEnabled = true
    @State private var isConfirmingReset = false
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
                                    .foregroundStyle(Palette.actionInk)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.65)
                                    .frame(width: 38, height: 38)
                                    .background(Palette.action, in: Circle())
                                    .accessibilityHidden(true)
                            }
                        Text(profile.name)
                            .fridgeHeading(FridgeType.heading)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                Section {
                    LabeledContent("Age", value: "\(profile.age)")
                    LabeledContent("Gender", value: profile.gender.label)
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
                    #if IPHONE_PREVIEW || DEBUG
                    Button {
                        Haptics.tap()
                        replaying = true
                    } label: {
                        Label("Replay onboarding", fridgeIcon: .iconReplay, size: 26)
                    }
                    .fullScreenCover(isPresented: $replaying) {
                        OnboardingView(replay: true)
                    }
                    #endif
                }
                Section {
                    Button("Delete Profile", role: .destructive) { isConfirmingReset = true }
                } footer: {
                    Text("Removes your profile and saved items from this iPhone and restarts setup.")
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
                    dismiss()
                    KeychainStore.set(nil, for: APIClient.assistantKey)
                    try? modelContext.delete(model: FridgeItem.self)
                    withAnimation { modelContext.delete(profile) }
                }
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
