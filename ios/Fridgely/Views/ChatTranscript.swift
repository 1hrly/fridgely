import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ChatTranscript: View {
    let profile: UserProfile
    let history: [ChatTurn]
    let pending: String?
    let latestResult: String?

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
                    #if IPHONE_PREVIEW
                    Link(destination: FridgelyLinks.support) {
                        FridgeIcon(.kitWarning, size: 20).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Report a problem to support")
                    #else
                    ReportMenu(kind: "answer", content: index == history.indices.last ? latestResult ?? turn.answer : turn.answer)
                    #endif
                }
                KitMarkdown(text: turn.answer)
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
            Text("What's on your mind? I'll use your kitchen settings and what's in your fridge to help.")
                .lineSpacing(4)
            FittingRow(spacing: 8) {
                Text("Cooking for \(kitchen.people)").kitBadge(.discovery)
                Text(kitchen.diet == .any ? kitchen.goal.rawValue : "\(kitchen.goal.rawValue) / \(kitchen.diet.rawValue)")
                    .kitBadge(.info)
            }
            #if IPHONE_PREVIEW
            Text(PreviewChat.unavailableReason ?? "On-device chat can answer questions but can't change your fridge.")
                .font(FridgeType.detail).foregroundStyle(Palette.muted)
            #else
            Text("You can review any changes before they're saved.")
                .font(FridgeType.detail).foregroundStyle(Palette.muted)
            #endif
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
