import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ChatTranscript: View {
    let profile: UserProfile
    let history: [ChatTurn]
    let pending: String?
    let latestResult: String?
    var animatedTurn: Int? = nil
    let stop: () -> Void

    var body: some View {
        if history.isEmpty && pending == nil {
            welcome
        }
        // Keep the outgoing bubble mounted when its request becomes a completed turn.
        ForEach(0..<(history.count + (pending == nil ? 0 : 1)), id: \.self) { index in
            let turn = history.indices.contains(index) ? history[index] : nil
            VStack(alignment: .leading, spacing: DS.inset) {
                question(turn?.question ?? pending ?? "")
                    .modifier(BubbleEntrance(enabled: turn == nil, outgoing: true))
                if let turn {
                    reply(turn, at: index)
                } else {
                    thinking
                }
            }
        }
    }

    private func reply(_ turn: ChatTurn, at index: Int) -> some View {
        VStack(alignment: .leading, spacing: DS.small) {
            HStack(spacing: DS.small) {
                FridgeMark(image: .fridgeAssistant).frame(width: 32, height: 32)
                Text("Wherearound AI").font(FridgeType.label)
                KitCopyButton(text: turn.answer)
                ReportMenu(kind: "answer", content: index == history.indices.last ? latestResult ?? turn.answer : turn.answer)
            }
            ChatReply(text: turn.answer, animate: index == animatedTurn)
                .accessibilityIdentifier("chatReply-\(index)")
                .padding(.horizontal, DS.itemSpacing)
                .padding(.vertical, DS.inset)
                .softSurface()
                .padding(.trailing, 32)
            if let outcome = turn.outcome {
                Text(status(outcome))
                    .kitBadge(outcome == .applied || outcome == .partial ? .discovery : .secondary)
            }
        }
        .foregroundStyle(Palette.ink)
        .modifier(BubbleEntrance(enabled: index == animatedTurn, outgoing: false))
    }

    private var thinking: some View {
        HStack(spacing: DS.inset) {
            FridgeMark(image: .fridgeThinking, looping: true).frame(width: 36, height: 36)
            KitLoading(label: "Thinking", kind: .reply)
                .accessibilityIdentifier("chatGenerating")
            Button("Stop", action: stop)
                .buttonStyle(KitButtonStyle(variant: .ghost))
                .accessibilityLabel("Stop reply")
        }
        .padding(.horizontal, DS.inset)
        .padding(.vertical, DS.small)
        .softSurface()
        .modifier(BubbleEntrance(enabled: true, outgoing: false, delay: 0.12))
    }

    private var welcome: some View {
        let name = profile.name.split(whereSeparator: \.isWhitespace).first
        let kitchen = profile.kitchen
        return VStack(spacing: DS.itemSpacing) {
            FridgeMark(image: .fridgeAssistant).frame(height: 134)
            Text(name.map { "Hi, \($0)!" } ?? "Hi there!").fridgeHeading()
            Text("Ask about dinner, log forgotten groceries or update your kitchen settings.")
                .lineSpacing(4)
            FittingRow(spacing: 8) {
                Text("Cooking for \(kitchen.people)").kitBadge(.discovery)
                Text(kitchen.diet == .any ? kitchen.goal.rawValue : "\(kitchen.goal.rawValue) / \(kitchen.diet.rawValue)")
                    .kitBadge(.info)
            }
            Text("You can review any changes before they're saved.")
                .font(FridgeType.detail).foregroundStyle(Palette.muted)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Palette.ink)
        .frame(maxWidth: .infinity)
    }

    private func question(_ text: String) -> some View {
        Text(text)
            .lineSpacing(3)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DS.itemSpacing)
            .padding(.vertical, DS.inset)
            .foregroundStyle(Palette.ink)
            .softSurface(fill: Palette.lilac)
            .padding(.leading, 32)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func status(_ outcome: ChatTurn.Outcome) -> String {
        switch outcome {
        case .applied: "Changes applied"
        case .partial: "Selected changes applied"
        case .discarded: "Changes discarded"
        case .undone: "Changes undone"
        }
    }
}

private struct BubbleEntrance: ViewModifier {
    let enabled: Bool
    let outgoing: Bool
    var delay = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var arrived = false

    func body(content: Content) -> some View {
        let visible = arrived || !enabled || reduceMotion || voiceOver
        content
            .scaleEffect(visible ? 1 : outgoing ? 0.72 : 0.88, anchor: outgoing ? .bottomTrailing : .topLeading)
            .opacity(visible ? 1 : 0)
            .offset(x: visible ? 0 : outgoing ? 12 : -12, y: visible ? 0 : outgoing ? 64 : 12)
            .onAppear {
                guard !visible else { return }
                withAnimation(.spring(duration: 0.5, bounce: 0.18).delay(delay)) { arrived = true }
            }
    }
}

// Reveal the checked answer without repeatedly parsing Markdown or shifting line breaks.
private struct ChatReply: View {
    let text: String
    let animate: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var shown = false

    var body: some View {
        KitMarkdown(text: text)
            .mask {
                GeometryReader { size in
                    LinearGradient(stops: [
                        .init(color: .black, location: 0.8),
                        .init(color: .clear, location: 1)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(width: size.size.width * 1.25, height: size.size.height * 1.25)
                    .offset(x: !animate || shown || reduceMotion || voiceOver ? 0 : -size.size.width * 1.25,
                            y: !animate || shown || reduceMotion || voiceOver ? 0 : -size.size.height * 1.25)
                }
            }
            .onAppear {
                guard animate, !shown else { return }
                let duration = min(1.45, 0.42 + Double(text.count) * 0.002)
                withAnimation(reduceMotion || voiceOver ? nil : .easeInOut(duration: duration).delay(0.12)) {
                    shown = true
                }
            }
    }
}

struct ChatStockSearch: View {
    let items: [FridgeItem]
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        let matches = items.filter { query.isEmpty || $0.name.localizedStandardContains(query) }
        NavigationStack {
            List {
                Section {
                    ForEach(matches) { item in
                        VStack(alignment: .leading) {
                            Text(verbatim: item.name).font(FridgeType.label)
                            if let quantity = item.quantity {
                                Text("\(quantity.formatted()) \(item.unit ?? "")")
                            }
                            Text(item.freshness.rawValue.capitalized)
                                .foregroundStyle(item.freshness == .expired ? Palette.cherry : Palette.muted)
                        }
                    }
                    if matches.isEmpty { Text("No matching groceries") }
                } header: {
                    Text("Groceries visible to chat")
                } footer: {
                    Text("Search stays on this phone. Frozen, reserved and claimed items are excluded.")
                }
            }
            .font(FridgeType.body)
            .scrollContentBackground(.hidden)
            .fridgeBackground()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Grocery name")
            .fridgeNavigationTitle(Text("Search fridge"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct KitMarkdown: View {
    let text: String

    private var content: AttributedString {
        // Keep the assistant's line breaks and emphasis, but never open model-provided URLs.
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard var result = try? AttributedString(markdown: text, options: options) else { return AttributedString(text) }
        result.link = nil
        result.imageURL = nil
        for run in result.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            result[run.range].font = FridgeType.label
        }
        return result
    }

    var body: some View {
        Text(content)
            .font(FridgeType.body)
            .foregroundStyle(Palette.ink)
            .lineSpacing(4)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct KitCopyButton: View {
    let text: String
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: text]], options: [.localOnly: true])
            copied = true
            Haptics.confirm()
            AccessibilityNotification.Announcement("Copied").post()
        } label: {
            FridgeIcon(copied ? .kitCheck : .kitCopy, size: 20)
        }
        .buttonStyle(KitButtonStyle(variant: .ghost, uniform: true))
        .accessibilityLabel(copied ? "Copied" : "Copy reply")
        .overlay(alignment: .top) {
            if copied {
                Text("Copied").kitBadge().fixedSize().offset(y: -22)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .task(id: copied) {
            guard copied else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            copied = false
        }
    }
}
