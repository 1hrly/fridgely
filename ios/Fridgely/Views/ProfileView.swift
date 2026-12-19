import SwiftData
import SwiftUI

struct ProfileView: View {
    let profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var isConfirmingReset = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        Text(profile.initials)
                            .font(.largeTitle.bold())
                            .foregroundStyle(.white)
                            .frame(width: 88, height: 88)
                            .background(Color.accentColor, in: Circle())
                        Text(profile.name)
                            .font(.title2.bold())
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
                    Button("Delete Profile", role: .destructive) { isConfirmingReset = true }
                } footer: {
                    Text("Removes your profile and saved items from this iPhone and restarts setup.")
                }
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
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
