import SwiftUI

struct DashboardGuide: View {
    enum Shortcut {
        case add, inventory(Freshness?), checkin, profile
        #if !IPHONE_PREVIEW
        case assistant(AssistantView.Mode)
        #endif
    }

    let items: [FridgeItem]
    let checkinTime: String
    let open: (Shortcut) -> Void
    @State private var isShowingGuide = false
    @State private var hasOpened = false
    @State private var pendingShortcut: Shortcut?

    var body: some View {
        Button {
            Haptics.tap()
            hasOpened = true
            isShowingGuide = true
        } label: {
            HStack(spacing: 0) {
                if items.isEmpty && !hasOpened {
                    Text("Need a hand?")
                        .font(FridgeType.medium(14, relativeTo: .subheadline))
                        .foregroundStyle(Palette.ink)
                        .padding(.leading, 18)
                }
                FridgeMark(image: .fridgeAssistant)
                    .frame(width: 58, height: 58)
            }
            .padding(3)
            .background(Palette.surface, in: Capsule())
            .overlay(alignment: .topTrailing) {
                Image(systemName: "questionmark")
                    .font(.footnote)
                    .foregroundStyle(Palette.actionInk)
                    .frame(width: 22, height: 22)
                    .background(Palette.action, in: Circle())
            }
            .shadow(color: .black.opacity(0.08), radius: 14, y: 5)
            .contentShape(Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityLabel("Fridgely guide")
        .accessibilityHint("Get help with groceries, expiry dates and check-ins.")
        .accessibilityIdentifier("dashboardGuide")
        .sheet(isPresented: $isShowingGuide, onDismiss: {
            // Wait for this sheet to close before presenting an editor or pushing inventory.
            if let pendingShortcut {
                self.pendingShortcut = nil
                open(pendingShortcut)
            }
        }) {
            GuideSheet(items: items, checkinTime: checkinTime) { shortcut in
                pendingShortcut = shortcut
                isShowingGuide = false
            }
            .presentationDetents([.fraction(0.72), .large])
            .presentationDragIndicator(.visible)
        }
    }
}

private struct GuideSheet: View {
    private enum Question: String, CaseIterable {
        case add = "How do I add groceries?"
        case expiry = "What should I use first?"
        case use = "How do I mark food as used?"
        case checkin = "Can I change my check-in time?"
        #if !IPHONE_PREVIEW
        case scan = "Can I add items from a photo?"
        case ask = "What can I ask Fridgely?"
        #endif
        case profile = "Where are my settings?"
    }

    private struct Reply {
        let mascot: ImageResource
        let message: LocalizedStringKey
        let action: String
        let shortcut: DashboardGuide.Shortcut
    }

    let items: [FridgeItem]
    let checkinTime: String
    let open: (DashboardGuide.Shortcut) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Question?
    @State private var position = ScrollPosition(edge: .top)
    @AccessibilityFocusState private var readingAnswer: Bool

    private var question: Question { selection ?? (items.isEmpty ? .add : .expiry) }

    private var reply: Reply {
        switch question {
        case .add:
            Reply(mascot: .fridgeBasket,
                  message: "Tap Add item and enter a name. Keep the unit on Items for six eggs, or choose g for a 500 g bag. Pick an expiry date if you know it, then tap Add.",
                  action: "Add an item", shortcut: .add)
        case .expiry:
            expiryReply
        case .use:
            Reply(mascot: .fridgeChef,
                  message: "Open your fridge and tap the three dots next to a grocery. Choose Use one to take six eggs down to five, Used to remove the last one, or Edit to change a weight.",
                  action: "Open my fridge", shortcut: .inventory(nil))
        case .checkin:
            Reply(mascot: .fridgeBell,
                  message: "Your daily check-in is set for \(checkinTime). Tap Check-in on the dashboard, turn the wheel to a new time, then tap Done.",
                  action: "Change check-in time", shortcut: .checkin)
        #if !IPHONE_PREVIEW
        case .scan:
            Reply(mascot: .fridgeCamera,
                  message: "Tap Scan fridge and sign in with Apple. Take a clear photo of a shelf, then review the suggestions and uncheck anything you don't want before tapping Apply changes.",
                  action: "Scan fridge", shortcut: .assistant(.scan))
        case .ask:
            Reply(mascot: .fridgeAssistant,
                  message: "Sign in with Apple to ask for a meal idea or say \"I bought six eggs and used two.\" You can undo grocery updates right in Ask Fridgely.",
                  action: "Ask Fridgely", shortcut: .assistant(.ask))
        #endif
        case .profile:
            Reply(mascot: .fridgePencil,
                  message: "Tap your initials at the top of the dashboard to see your profile and check-in time. Turn off App haptics there if you prefer not to feel taps.",
                  action: "Open profile", shortcut: .profile)
        }
    }

    private var expiryReply: Reply {
        // Match the dashboard's "Use these first" list even if older items are past their date.
        let soon = items.first { $0.freshness == .soon }
        guard let next = soon ?? items.first(where: { $0.expiresAt != nil }) else {
            return Reply(mascot: .fridgeCalendar,
                         message: "Add an expiry date and I'll show the grocery under Use these first when it's two days away. To set a date later, open your fridge and tap the item.",
                         action: items.isEmpty ? "Add an item" : "Open my fridge", shortcut: items.isEmpty ? .add : .inventory(nil))
        }
        switch next.freshness {
        case .expired:
            return Reply(mascot: .fridgeCalendar,
                         message: "\(next.name) is past its date. Review the Expired list separately. For groceries coming up in the next two days, look under Soon.",
                         action: "Review expired items", shortcut: .inventory(.expired))
        case .soon:
            return Reply(mascot: .fridgeSoon,
                         message: "\(next.name): \(next.expiryLabel). Check Use these first for groceries due today or in the next two days, earliest first.",
                         action: "See what's expiring", shortcut: .inventory(.soon))
        case .fresh:
            return Reply(mascot: .fridgeFresh,
                         message: "Nothing is due in the next two days. \(next.name) has the next date. Open your fridge to see groceries in expiry order or search by name or category.",
                         action: "Open my fridge", shortcut: .inventory(nil))
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    answer(reply)
                    Text("Ask another question")
                        .font(FridgeType.label)
                        .foregroundStyle(Palette.muted)
                        .accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        ForEach(Question.allCases.filter { $0 != question }, id: \.self) { topic in
                            Button {
                                Haptics.tick()
                                selection = topic
                            } label: {
                                HStack {
                                    Text(topic.rawValue).multilineTextAlignment(.leading)
                                    Spacer()
                                    Image(systemName: "arrow.up.left").foregroundStyle(Color.accentColor)
                                        .accessibilityHidden(true)
                                }
                                .padding(.vertical, 12)
                                .frame(minHeight: 48)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .foregroundStyle(Palette.ink)
                    .softSurface()
                }
                .padding(16)
            }
            .scrollPosition($position)
            .onChange(of: selection) {
                position.scrollTo(edge: .top)
                readingAnswer = true
            }
            .fridgeBackground()
            .fridgeNavigationTitle(Text("Fridgely guide"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func answer(_ reply: Reply) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    FridgeMark(image: reply.mascot).frame(width: 76, height: 76)
                    Text(question.rawValue)
                        .fridgeHeading(FridgeType.heading)
                }
                Text(reply.message)
                    .lineSpacing(5)
                    .foregroundStyle(Palette.ink)
            }
            .accessibilityElement(children: .combine)
            .accessibilityFocused($readingAnswer)
            Button { open(reply.shortcut) } label: {
                HStack {
                    Text(reply.action)
                    Spacer()
                    Image(systemName: "arrow.right")
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(PrimaryActionStyle())
            .accessibilityIdentifier("guideShortcut")
        }
        .padding(18)
        .softSurface()
    }
}
