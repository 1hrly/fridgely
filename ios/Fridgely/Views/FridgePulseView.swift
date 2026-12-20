import SwiftData
import SwiftUI

struct SwipeCard<Content: View>: View {
    let left: String
    let right: String
    var up: String?
    let onLeft: () -> Void
    let onRight: () -> Void
    var onUp: (() -> Void)?
    @ViewBuilder let content: () -> Content
    @GestureState private var drag = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func target(_ offset: CGSize) -> String? {
        if abs(offset.height) > abs(offset.width) { return offset.height < -65 ? up : nil }
        if offset.width < -65 { return left }
        if offset.width > 65 { return right }
        return nil
    }

    var body: some View {
        content()
            .contentShape(Rectangle())
            .overlay {
                if let hint = target(drag) {
                    Text(hint).font(FridgeType.heading)
                        .foregroundStyle(.white)
                        .padding().background(Palette.violetFill, in: Capsule())
                }
            }
            .rotationEffect(.degrees(reduceMotion ? 0 : Double(drag.width / 18)))
            .offset(x: reduceMotion ? 0 : drag.width, y: reduceMotion || up == nil ? 0 : min(0, drag.height))
            .animation(reduceMotion ? nil : .snappy, value: drag == .zero)
            .onChange(of: target(drag)) { _, value in if value != nil { Haptics.tick() } }
            // Only the dinner card owns upward swipes. Pulse and cooking let the page scroll.
            .gesture(swipe, isEnabled: up != nil)
            .simultaneousGesture(swipe, isEnabled: up == nil)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 16)
            .updating($drag) { value, state, _ in state = value.translation }
            .onEnded { value in
                guard let action = target(value.translation) else { return }
                if action == left { onLeft() }
                else if action == right { onRight() }
                else { onUp?() }
            }
    }
}

struct FridgePulseView: View {
    let profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cards: [AssistantUpdate.Snapshot]
    @State private var answers: [AssistantUpdate] = []
    @State private var failed = false

    init(profile: UserProfile, items: [FridgeItem]) {
        self.profile = profile
        let due = items.filter { $0.available && !Calendar.current.isDateInToday($0.checkedAt ?? .distantPast) }
            .sorted {
                if ($0.produceConcern == nil) != ($1.produceConcern == nil) { return $0.produceConcern != nil }
                return ($0.effectiveExpiry ?? .distantFuture, $0.updatedAt) < ($1.effectiveExpiry ?? .distantFuture, $1.updatedAt)
            }
        _cards = State(initialValue: due.prefix(3).map(AssistantUpdate.Snapshot.init))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.sectionSpacing) {
                    if answers.count < cards.count {
                        let current = cards[answers.count]
                        HStack {
                            KitCircularProgress(value: Double(answers.count), total: Double(cards.count)).accessibilityHidden(true)
                            Text("\(answers.count + 1) of \(cards.count)").font(FridgeType.label.monospacedDigit())
                        }
                        question(current).id(current.id)
                    } else {
                        KitEmptyMessage(title: cards.isEmpty ? "Nothing to check right now" : "Fridge checked!",
                                        detail: cards.isEmpty ? "New or unchecked groceries will show up here." : "You checked \(answers.count) groceries. No dates changed.",
                                        mascot: .fridgePulse)
                    }
                }
                .multilineTextAlignment(.center)
                .padding(DS.screenPadding)
                .animation(reduceMotion ? nil : .snappy, value: answers.count)
            }
            .fridgeActionBar {
                if answers.count < cards.count {
                    actions(cards[answers.count])
                } else {
                    Button("Back to fridge") { dismiss() }.buttonStyle(KitButtonStyle())
                }
                if !answers.isEmpty {
                    Button(action: undo) { Label("Undo last reply", fridgeIcon: .kitUndo).frame(minHeight: 44) }
                }
            }
            .fridgeBackground()
            .fridgeNavigationTitle(Text("Fridge Pulse"))
            .toolbar { Button("Done") { dismiss() } }
            .alert("This shelf changed. Reopen Fridge Pulse to check again.", isPresented: $failed) {
                Button("OK") { dismiss() }
            }
        }
    }

    @ViewBuilder private func question(_ current: AssistantUpdate.Snapshot) -> some View {
        let food = current.food
        let amount = food.quantity ?? 1
        let (partial, title) = partialReply(food)
        SwipeCard(left: "Finished", right: "Still here",
                  onLeft: { reply(current, 0) }, onRight: { reply(current, amount) }) {
            VStack(alignment: .leading, spacing: DS.itemSpacing) {
                GroceryLine {
                    HStack(spacing: DS.inset) {
                        FridgeIcon(GroceryIcon.image(for: food.name, category: food.category), size: DS.rowHeight)
                        VStack(alignment: .leading, spacing: DS.small) {
                            Text("Still got \(food.name)?").fridgeHeading(FridgeType.heading)
                            if let concern = current.shelf.produceConcern {
                                Text(concern.reason).font(FridgeType.detail).foregroundStyle(Palette.amber)
                            }
                            if let date = current.expiresAt {
                                Text(current.batch.labelExpiryDate == nil
                                     ? ExpiryText.relative(date, estimated: true)
                                     : "Expires \(date.formatted(date: .abbreviated, time: .omitted))")
                                    .font(FridgeType.caption).foregroundStyle(Palette.amber)
                            }
                        }
                    }
                } amount: {
                    VStack(alignment: .trailing, spacing: DS.small) {
                        Text(food.amount.isEmpty ? "1" : food.amount).font(FridgeType.heading)
                        Text("on the shelf").font(FridgeType.caption).foregroundStyle(Palette.muted)
                    }
                }
                Divider()
                if partial > 0 {
                    Text("Tap for \(title.lowercased())").font(FridgeType.detail).foregroundStyle(Palette.muted)
                } else {
                    Text("Tap if it's still here").font(FridgeType.detail).foregroundStyle(Palette.muted)
                }
            }
            .padding(DS.screenPadding).frame(maxWidth: .infinity)
            .softSurface()
            .background {
                if answers.count + 1 < cards.count {
                    RoundedRectangle(cornerRadius: DS.cardRadius).fill(Palette.lilac).padding(.horizontal, 12).offset(y: 10)
                }
            }
        }
        .onTapGesture { if partial > 0 { reply(current, partial) } else { reply(current, amount) } }
        Text("Swipe left if finished, right if still here.").font(FridgeType.detail)
    }

    private func partialReply(_ food: AssistantFood) -> (Double, String) {
        let amount = food.quantity ?? 1
        if AssistantFood.isCount(food.unit), amount.rounded() == amount, !Int(amount).isMultiple(of: 2) {
            return (amount - 1, "Used one")
        }
        return (amount / 2, "Half left")
    }

    private func actions(_ card: AssistantUpdate.Snapshot) -> some View {
        let (partial, title) = partialReply(card.food)
        return FittingRow(spacing: 6) {
            response("Finished", tone: .danger) { reply(card, 0) }
            if partial > 0 {
                response(title, tone: .warning) { reply(card, partial) }
            }
            response("Still here", tone: .discovery) { reply(card, card.food.quantity ?? 1) }
        }
    }

    private func response(_ title: String, tone: KitTone, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity)
        }.buttonStyle(KitButtonStyle(variant: .soft, tone: tone))
    }

    private func reply(_ current: AssistantUpdate.Snapshot, _ remaining: Double) {
        guard answers.count < cards.count, cards[answers.count].id == current.id else { return }
        do {
            let batch = try AssistantUpdate(checking: current, remaining: remaining, hour: profile.checkinHour, source: .calibrated)
            try KitchenStore.shared.dispatch(.review(batch), in: context)
            answers.append(batch)
            if answers.count == cards.count { Haptics.notify(.success) } else { Haptics.confirm() }
        } catch { failed = true }
    }

    private func undo() {
        guard let batch = answers.last else { return }
        do {
            try KitchenStore.shared.dispatch(.review(batch, undo: true), in: context)
            answers.removeLast()
            Haptics.tap()
        } catch { failed = true }
    }
}
