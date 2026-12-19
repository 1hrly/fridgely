import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ChatTranscript: View {
    let profile: UserProfile
    let history: [ChatTurn]
    let pending: String?
    let latestResult: String?
    let stop: () -> Void

    var body: some View {
        if history.isEmpty && pending == nil {
            welcome
        }
        ForEach(history.indices, id: \.self) { index in
            let turn = history[index]
            question(turn.question)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    FridgeMark(image: .fridgeAssistant).frame(width: 36, height: 36)
                    Text("Fridgely").font(FridgeType.label)
                    Spacer(minLength: 0)
                    KitCopyButton(text: turn.answer)
                    ReportMenu(kind: "answer", content: index == history.indices.last ? latestResult ?? turn.answer : turn.answer)
                }
                ChatReply(text: turn.answer)
                    .accessibilityIdentifier("chatReply-\(index)")
                if let outcome = turn.outcome {
                    Text(status(outcome))
                        .kitBadge(outcome == .applied || outcome == .partial ? .discovery : .secondary)
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 16)
            .foregroundStyle(Palette.ink)
            .softSurface()
        }
        if let pending {
            question(pending)
            HStack(spacing: 10) {
                FridgeMark(image: .fridgeThinking, looping: true).frame(width: 48, height: 48)
                KitLoading(label: "Thinking", kind: .reply)
                    .accessibilityIdentifier("chatGenerating")
                Button("Stop", action: stop)
                    .buttonStyle(KitButtonStyle(variant: .ghost))
                    .accessibilityLabel("Stop reply")
            }
            .padding(10)
            .softSurface()
        }
    }

    private var welcome: some View {
        let name = profile.name.split(whereSeparator: \.isWhitespace).first
        let kitchen = profile.kitchen
        return VStack(spacing: 14) {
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
            .padding(14)
            .foregroundStyle(Palette.ink)
            .background(Palette.lilac, in: RoundedRectangle(cornerRadius: KitToken.radius3XL))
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

// Reveal the checked answer without repeatedly parsing Markdown or shifting line breaks.
private struct ChatReply: View {
    let text: String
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
                    ], startPoint: .top, endPoint: .bottom)
                    .frame(height: size.size.height * 1.25)
                    .offset(y: shown || reduceMotion || voiceOver ? 0 : -size.size.height * 1.25)
                }
            }
            .onAppear {
                guard !shown else { return }
                let duration = min(0.85, 0.24 + Double(text.count) * 0.0015)
                withAnimation(reduceMotion || voiceOver ? nil : .easeOut(duration: duration)) {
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
            .fridgeBackground(hour: 15)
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
