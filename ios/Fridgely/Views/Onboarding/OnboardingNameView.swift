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
                    Circle().fill(Setup.lime)
                    if initials.isEmpty {
                        Image(systemName: "person.fill")
                    } else {
                        Text(initials).lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .frame(width: 48, height: 48)
                .accessibilityHidden(true)
                TextField("Your name", text: $name)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.continue)
                    .focused($isNameFocused)
                    .onSubmit(onContinue)
                if !name.isEmpty {
                    Button("Clear name", systemImage: "xmark.circle.fill") {
                        Haptics.tap()
                        name = ""
                        isNameFocused = true
                    }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(Setup.muted)
                    .frame(width: 44, height: 44)
                }
            }
            .padding(12)
            .setupSurface(selected: isNameFocused)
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
