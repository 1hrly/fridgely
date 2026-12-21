import AVFoundation
import SwiftUI

struct OnboardingPage<Artwork: View, Accessory: View>: View {
    let prompt: TourPrompt
    var personalizedTitle: String?
    @ViewBuilder var artwork: Artwork
    @ViewBuilder var accessory: Accessory

    @EnvironmentObject private var narrator: TourNarrator
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("fridgely.tourVoice") private var aloud = true
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 40

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                TourLayout(height: proxy.size.height) {
                    bubble
                    artwork
                        .environment(\.tourIntroduction, narrator.phase == .idle ? nil :
                            TourIntroduction(reader: prompt.reader, phase: narrator.phase, answer: { narrator.stop() }))
                        .accessibilityHidden(true)
                    Text(personalizedTitle ?? prompt.title)
                        .font(TourType.headline(titleSize))
                        .tracking(-titleSize * 0.035)
                        .foregroundStyle(TourType.ink)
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
        .onAppear { introduce() }
        .onChange(of: scenePhase) { if scenePhase != .active { narrator.stop() } }
        .onChange(of: voiceOver) { narrator.stop() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in narrator.stop() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.silenceSecondaryAudioHintNotification)) { _ in narrator.stop() }
    }

    private func introduce() {
        guard !voiceOver else { return }
        narrator.introduce(prompt.script, aloud: aloud, reduceMotion: reduceMotion)
    }

    private var bubble: some View {
        HStack(spacing: DS.inset) {
            Text(prompt.line)
                .font(TourType.body)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(TourType.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !voiceOver {
                Button {
                    Haptics.tap()
                    aloud.toggle()
                    if aloud { introduce() } else { narrator.stop() }
                } label: {
                    FridgeIcon(aloud ? .kitSoundOnReadOutLoudSpeaker : .kitSoundOffSpeaker, size: 20)
                }
                .buttonStyle(KitButtonStyle(variant: .soft, tone: .discovery, uniform: true))
                .accessibilityLabel("Sprig’s voice")
                .accessibilityValue(aloud ? "On" : "Off")
                .accessibilityIdentifier("tourVoice")
            }
        }
        .padding(.leading, DS.cardPadding)
        .padding(.trailing, DS.inset)
        .padding(.vertical, DS.inset)
        .background {
            let shape = RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous)
            ZStack {
                shape.fill(Color(hex: 0xEDE3D3)).offset(y: 3)
                shape.fill(LinearGradient(colors: [.white, Color(hex: 0xFDFBF7)], startPoint: .top, endPoint: .bottom))
                Rectangle().fill(Color(hex: 0xFDFBF7))
                    .frame(width: DS.screenPadding, height: DS.screenPadding)
                    .rotationEffect(.degrees(45))
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .offset(y: DS.inset)
            }
            .shadow(color: TourType.ink.opacity(0.06), radius: DS.small, y: 3)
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
