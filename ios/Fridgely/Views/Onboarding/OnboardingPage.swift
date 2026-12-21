import SwiftUI

struct OnboardingPage<Artwork: View, Accessory: View>: View {
    let prompt: TourPrompt
    var personalizedTitle: String?
    @ViewBuilder var artwork: Artwork
    @ViewBuilder var accessory: Accessory

    @EnvironmentObject private var intro: TourIntro
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var reply: String?
    @State private var said = false

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                TourLayout(height: proxy.size.height) {
                    TourBubble(line: prompt.line, reply: reply, visible: said,
                               floating: said && scenePhase == .active)
                    artwork
                        .environment(\.tourIntroduction, intro.phase == .idle ? nil :
                            TourIntroduction(reader: prompt.reader, phase: intro.phase, answer: { [intro] in intro.stop() }))
                        .accessibilityHidden(true)
                    Text(personalizedTitle ?? prompt.title)
                        .fridgeHeading(color: TourType.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilitySortPriority(1)
                    VStack(spacing: 0) { accessory }
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, DS.screenPadding)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .onPreferenceChange(KitchenReply.self) { reply = $0 }
        .onAppear {
            // VoiceOver reads the bubble right away instead of waiting for Sprig.
            if voiceOver { said = true } else { intro.start(reduceMotion: reduceMotion) }
        }
        // The bubble pops in as Sprig looks up, or as soon as an answer cuts the
        // reading short.
        .onChange(of: intro.phase) { if intro.phase != .reading { said = true } }
        .onChange(of: scenePhase) { if scenePhase != .active { intro.stop() } }
        .onChange(of: voiceOver) { intro.stop() }
    }
}

/// Sprig's instruction as a soft 3D chat bubble, like the welcome greetings.
/// It pops up from behind Sprig, floats gently and points down at it. Reduce
/// Motion and inactive scenes keep it still.
private struct TourBubble: View {
    let line: String
    let reply: String?
    let visible: Bool
    let floating: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lifted = false

    var body: some View {
        let tail = DS.itemSpacing
        // Keep the instruction's height when a short reply replaces it.
        ZStack(alignment: .leading) {
            Text(line)
                .font(FridgeType.body)
                .opacity(reply == nil ? 1 : 0)
                .accessibilityHidden(reply != nil)
            if let reply {
                Text(reply).font(FridgeType.heading)
            }
        }
        .lineSpacing(2)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(BubbleTone.note.ink)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: reply)
        .padding(.horizontal, DS.cardPadding)
        .padding(.vertical, DS.itemSpacing)
        .padding(.bottom, tail)
        .background {
            BubbleBody(tone: .note, tail: tail, centered: true, maxRadius: DS.cardRadius, depth: 3)
        }
        .frame(maxWidth: 340)
        .rotationEffect(.degrees(reduceMotion ? 0 : (lifted ? -0.6 : -1.6)))
        .offset(y: lifted ? -3 : 0)
        .scaleEffect(visible || reduceMotion ? 1 : 0.55, anchor: .bottom)
        .opacity(visible ? 1 : 0)
        .animation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.4), value: visible)
        .task(id: floating && !reduceMotion) {
            guard floating, !reduceMotion else {
                withAnimation(.easeOut(duration: 0.3)) { lifted = false }
                return
            }
            try? await Task.sleep(for: .seconds(0.9))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
                lifted = true
            }
        }
        .padding(.horizontal, DS.inset)
    }
}

/// Measure the actual wrapped prompt and controls first. Sprig takes the
/// remaining room, with a scrollable minimum for keyboards and large text.
private struct TourLayout: Layout {
    let height: CGFloat

    private func sizes(width: CGFloat, views: Subviews) -> [CGFloat] {
        let fit = ProposedViewSize(width: width, height: nil)
        let bubble = views[0].sizeThatFits(fit).height
        let heading = views[2].sizeThatFits(fit).height
        let controls = views[3].sizeThatFits(fit).height
        let available = height - bubble - heading - controls - DS.inset - DS.sectionSpacing - DS.itemSpacing * 3
        let art = max(DS.scanMascotHeight, min(width * 0.84, available))
        let extra = max(0, available - art)
        return [DS.inset + extra * 0.2, bubble, DS.sectionSpacing + extra * 0.25, art,
                DS.itemSpacing, heading, DS.itemSpacing + extra * 0.25, controls, DS.itemSpacing + extra * 0.3]
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        return CGSize(width: width, height: sizes(width: width, views: subviews).reduce(0, +))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = sizes(width: bounds.width, views: subviews)
        var y = bounds.minY
        for (i, view) in subviews.enumerated() {
            y += sizes[i * 2]
            let h = sizes[i * 2 + 1]
            view.place(at: CGPoint(x: bounds.midX, y: y), anchor: .top,
                       proposal: ProposedViewSize(width: bounds.width, height: h))
            y += h
        }
    }
}
