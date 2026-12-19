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
            .sorted { ($0.expiresAt ?? .distantFuture, $0.updatedAt) < ($1.expiresAt ?? .distantFuture, $1.updatedAt) }
        _cards = State(initialValue: due.prefix(3).map(AssistantUpdate.Snapshot.init))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    if answers.count < cards.count {
                        let current = cards[answers.count]
                        Text("\(answers.count + 1) of \(cards.count)").font(FridgeType.label.monospacedDigit())
                        question(current).id(current.id)
                    } else {
                        FridgeMark(image: .fridgeChampion).frame(height: 210)
                        Text(cards.isEmpty ? "Nothing to check right now" : "Fridge checked!").fridgeHeading()
                        Text(cards.isEmpty ? "New or unchecked groceries will show up here." : "You checked \(answers.count) groceries. No dates changed.")
                    }
                }
                .multilineTextAlignment(.center)
                .padding(20)
                .animation(reduceMotion ? nil : .snappy, value: answers.count)
            }
            .fridgeActionBar {
                if answers.count < cards.count {
                    actions(cards[answers.count])
                } else {
                    Button("Back to fridge") { dismiss() }.buttonStyle(PrimaryActionStyle())
                }
                if !answers.isEmpty {
                    Button(action: undo) { Label("Undo last reply", fridgeIcon: .iconUndo).frame(minHeight: 44) }
                }
            }
            .fridgeBackground(hour: profile.checkinHour)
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
            VStack(spacing: 14) {
                FridgeIcon(GroceryIcon.image(for: food.name, category: food.category), size: 124)
                Text("Still got \(food.name)?").fridgeHeading()
                Text("\(food.amount.isEmpty ? "1" : food.amount) on the shelf").font(FridgeType.label)
                if let date = current.expiresAt {
                    Text("Expires \(date.formatted(date: .abbreviated, time: .omitted))").foregroundStyle(Palette.amber)
                }
                if partial > 0 {
                    Text("Tap for \(title.lowercased())").font(FridgeType.detail).foregroundStyle(Palette.muted)
                } else {
                    Text("Tap if it's still here").font(FridgeType.detail).foregroundStyle(Palette.muted)
                }
            }
            .padding(24).frame(maxWidth: .infinity)
            .softSurface()
            .background {
                if answers.count + 1 < cards.count {
                    RoundedRectangle(cornerRadius: 22).fill(Palette.lilac).padding(.horizontal, 12).offset(y: 10)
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
            response("Finished", color: Palette.blush) { reply(card, 0) }
            if partial > 0 {
                response(title, color: Palette.butter) { reply(card, partial) }
            }
            response("Still here", color: Palette.lilac) { reply(card, card.food.quantity ?? 1) }
        }
    }

    private func response(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(FridgeType.label).padding(.horizontal, 10).padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(color, in: Capsule())
        }.buttonStyle(SetupPressStyle())
    }

    private func reply(_ current: AssistantUpdate.Snapshot, _ remaining: Double) {
        guard answers.count < cards.count, cards[answers.count].id == current.id else { return }
        do {
            let batch = try AssistantUpdate(checking: current, remaining: remaining, hour: profile.checkinHour)
            try batch.save(in: context, profile: profile, excluding: [], undo: false)
            answers.append(batch)
            if answers.count == cards.count { Haptics.notify(.success) } else { Haptics.confirm() }
        } catch { failed = true }
    }

    private func undo() {
        guard let batch = answers.last else { return }
        do {
            try batch.save(in: context, profile: profile, excluding: [], undo: true)
            answers.removeLast()
            Haptics.tap()
        } catch { failed = true }
    }
}
