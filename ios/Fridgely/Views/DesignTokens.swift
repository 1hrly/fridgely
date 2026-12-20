import SwiftUI

// Keep artwork coordinates and native system chrome independent of layout metrics.
nonisolated enum DS {
    static let small: CGFloat = 4
    static let inset: CGFloat = 8
    static let itemSpacing: CGFloat = 12
    static let screenPadding: CGFloat = 16
    static let cardPadding: CGFloat = 16
    static let sectionSpacing: CGFloat = 24

    static let headerHeight: CGFloat = 52
    static let chipHeight: CGFloat = 36
    static let rowHeight: CGFloat = 48
    static let inventoryHeight: CGFloat = 72
    static let gridCardHeight: CGFloat = 180
    static let statusBannerHeight: CGFloat = 96
    static let ctaHeight: CGFloat = 54
    static let badgeWidth: CGFloat = 48
    static let amountWidth: CGFloat = 72
    static let deckHeight: CGFloat = 440
    static let scanPhotoHeight: CGFloat = 160
    static let scanMascotHeight: CGFloat = 120
    static let scanMessageHeight: CGFloat = 144
    static let inspectorHeight: CGFloat = 720
    static let cardRadius: CGFloat = 20
    static let innerRadius: CGFloat = 12
    static let pillRadius: CGFloat = 999
}

struct AppScreenHeader<Leading: View, Trailing: View>: View {
    let title: String
    var hideTitle = false
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing
    @State private var sides: [CGFloat] = [0, 0]

    var body: some View {
        ZStack {
            // Keep the centered title clear of the wider control cluster.
            Text(title)
                .font(FridgeType.medium(24, relativeTo: .title2)).tracking(-0.5)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, max(DS.headerHeight, (sides.max() ?? 0) + DS.inset))
                .accessibilityAddTraits(.isHeader)
                .opacity(hideTitle ? 0 : 1)
            HStack(spacing: 0) {
                leading().onGeometryChange(for: CGFloat.self) { $0.size.width } action: { sides[0] = $0 }
                Spacer(minLength: 0)
                trailing().onGeometryChange(for: CGFloat.self) { $0.size.width } action: { sides[1] = $0 }
            }
        }
        .frame(height: DS.headerHeight)
        .padding(.horizontal, DS.screenPadding)
    }
}

struct DashboardIntro: View {
    let mascot: ImageResource
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: DS.itemSpacing) {
            GroceryArt(mascot: mascot)
                .frame(width: DS.scanMascotHeight, height: DS.scanMascotHeight)
                .accessibilityHidden(true)
            Text(title).fridgeHeading(FridgeType.title).accessibilityAddTraits(.isHeader)
            Text(detail).font(FridgeType.body).foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, DS.sectionSpacing)
    }
}

struct AppScreenShell<Leading: View, Trailing: View, Content: View>: View {
    let title: String
    var hideTitle = false
    var overFridgeSky = false
    var ownsScrollView = false
    var pageOffset: CGFloat = 0
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            TimelineView(.everyMinute) { tick in
                let night = Daylight(hour: Calendar.current.component(.hour, from: tick.date)).night
                AppScreenHeader(title: title, hideTitle: hideTitle, leading: leading, trailing: trailing)
                    .foregroundStyle(overFridgeSky && night ? Palette.ivory : Palette.midnight)
            }
            if ownsScrollView {
                content().offset(x: pageOffset)
            } else {
                ScrollView {
                    VStack(spacing: DS.sectionSpacing, content: content)
                        .padding(.horizontal, DS.screenPadding)
                        .padding(.top, DS.inset)
                        .padding(.bottom, DS.sectionSpacing)
                }
                .scrollBounceBehavior(.always, axes: .vertical)
                .offset(x: pageOffset)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}

private struct GridTitle: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size

    func body(content: Content) -> some View {
        if size.isAccessibilitySize {
            content.fixedSize(horizontal: false, vertical: true)
        } else {
            content.lineLimit(2, reservesSpace: true)
        }
    }
}

extension View {
    func gridTitle() -> some View { modifier(GridTitle()) }

    func liveValue() -> some View {
        monospacedDigit().contentTransition(.numericText())
    }

    func deckSlot() -> some View {
        frame(maxWidth: .infinity, minHeight: DS.deckHeight)
    }
}
