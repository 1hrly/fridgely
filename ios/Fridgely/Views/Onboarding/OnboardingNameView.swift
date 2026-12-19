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
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Palette.cherry)
                    if initials.isEmpty {
                        FridgeIcon(.iconPerson, size: 34)
                    } else {
                        Text(initials).lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
                .font(FridgeType.label)
                .foregroundStyle(Palette.surface)
                .frame(width: 48, height: 48)
                .accessibilityHidden(true)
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
                        FridgeIcon(.iconClose, size: 20)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Clear name")
                    .foregroundStyle(Palette.muted)
                }
            }
            .padding(12)
            .softSurface(fill: isNameFocused ? Palette.sky : Palette.surface)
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
