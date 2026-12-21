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

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                TourLayout(height: proxy.size.height) {
                    artwork
                        .environment(\.tourIntroduction, intro.phase == .idle || reduceMotion || voiceOver ? nil :
                            TourIntroduction(reader: prompt.reader, phase: intro.phase, answer: { [intro] in intro.stop() }))
                        .accessibilityHidden(true)
                    VStack(spacing: DS.small) {
                        Text(personalizedTitle ?? prompt.title)
                            .fridgeHeading(color: TourType.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text(prompt.line)
                            .font(FridgeType.detail)
                            .frame(maxWidth: 330)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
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
        .overlay(alignment: .top) {
            if let reply = intro.reply {
                Text(reply.text ?? "•••")
                    .font(FridgeType.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(Palette.violetFill)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, DS.itemSpacing)
                    .padding(.vertical, 8)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: DS.innerRadius))
                    .frame(maxWidth: 310)
                    .padding(.top, DS.small)
                    .id(reply.id)
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.82, anchor: .bottom)))
                    .allowsHitTesting(false)
                    .onAppear {
                        if voiceOver, let text = reply.text { AccessibilityNotification.Announcement(text).post() }
                    }
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.24), value: intro.reply?.id)
        .onAppear { if !voiceOver { intro.start(reduceMotion: reduceMotion) } }
        .onChange(of: scenePhase) { if scenePhase != .active { intro.clear() } }
        .onChange(of: voiceOver) { intro.stop() }
    }
}

/// Measure the actual wrapped prompt and controls first. Sprig takes the
/// remaining room, with a scrollable minimum for keyboards and large text.
private struct TourLayout: Layout {
    let height: CGFloat

    private func sizes(width: CGFloat, views: Subviews) -> [CGFloat] {
        let fit = ProposedViewSize(width: width, height: nil)
        let top = DS.rowHeight + DS.small
        let heading = views[1].sizeThatFits(fit).height
        let controls = views[2].sizeThatFits(fit).height
        let available = height - top - heading - controls - DS.itemSpacing * 3
        let art = max(DS.scanMascotHeight, min(width * 0.84, available))
        let extra = max(0, available - art)
        return [top + extra * 0.45, art,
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
