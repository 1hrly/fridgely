import SwiftUI

struct OnboardingNameView: View {
    @Binding var name: String
    let onContinue: () -> Void
    @FocusState private var isNameFocused: Bool

    private var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    var body: some View {
        OnboardingPage(
            title: "What's your name?",
            message: "What should we call you when you open your fridge?"
        ) {
            GroceryArt(mascot: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .fridgePencil : .fridgeAutograph)
        } accessory: {
            HStack(spacing: DS.itemSpacing) {
                KitAvatar(initials: initials, size: 40)
                TextField("Your name", text: $name)
                    .font(FridgeType.body)
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.continue)
                    .focused($isNameFocused)
                    .onSubmit(onContinue)
                if !name.isEmpty {
                    Button {
                        Haptics.tap()
                        name = ""
                        isNameFocused = true
                    } label: {
                        FridgeIcon(.kitX, size: 20)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Clear name")
                    .foregroundStyle(Palette.muted)
                }
            }
            .kitInput(focused: isNameFocused)
        }
        .onAppear { isNameFocused = true }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .name)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
