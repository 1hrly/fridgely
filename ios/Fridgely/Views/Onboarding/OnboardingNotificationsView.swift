import SwiftUI

struct OnboardingNotificationsView: View {
    @EnvironmentObject private var intro: TourIntro
    let checkinHour: Int
    let replay: Bool

    @State private var reply: ExpiryReminder.Action?

    private var mascot: ImageResource {
        switch reply {
        case .half: .fridgeHalf
        case .one: .fridgeOne
        case .finished: .fridgeFinished
        case .still: .fridgeKeep
        case .tossed: .fridgeCompost
        case nil: .fridgeBell
        }
    }

    var body: some View {
        OnboardingPage(prompt: .notifications(replay: replay)) {
            GroceryArt(mascot: mascot)
        } accessory: {
            VStack(alignment: .leading, spacing: DS.itemSpacing) {
                HStack {
                    Label("Fridgely", fridgeIcon: .kitBell, size: 24)
                        .font(FridgeType.label)
                    Spacer()
                    Text(UserProfile.label(forHour: checkinHour))
                        .font(FridgeType.detail)
                        .foregroundStyle(Palette.muted)
                }
                Text("Try it out. Your spinach expires tomorrow. Do you still have it?")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: DS.itemSpacing)], spacing: DS.itemSpacing) {
                    ForEach(ExpiryReminder.Kind.divisible.actions, id: \.self) { action in
                        Button {
                            Haptics.tick()
                            reply = reply == action ? nil : action
                        } label: {
                            Text(action.title).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(KitButtonStyle(variant: .soft, tone: reply == action ? .discovery : .secondary))
                        .accessibilityAddTraits(reply == action ? .isSelected : [])
                        .accessibilityHint("Practice only. Your groceries won’t change.")
                    }
                }
            }
            .padding(DS.screenPadding)
            .softSurface()
        }
        .onChange(of: reply) { intro.respond(reply?.rawValue ?? "reset", in: .routine) }
        #if IPHONE_PREVIEW
        .onReceive(NotificationCenter.default.publisher(for: InteractionCheck.press)) { note in
            guard ProcessInfo.processInfo.arguments.contains("-reactionCheck"),
                  ProcessInfo.processInfo.arguments.contains("-uiTesting"),
                  let index = note.object as? Int,
                  ExpiryReminder.Kind.divisible.actions.indices.contains(index - 1) else { return }
            reply = ExpiryReminder.Kind.divisible.actions[index - 1]
        }
        #endif
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .notifications)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
