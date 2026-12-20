import SwiftUI

extension Color {
    nonisolated init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

enum FridgeType {
    static let hero = medium(44, relativeTo: .largeTitle)
    static let title = medium(KitToken.headingXL, relativeTo: .title)
    static let heading = medium(KitToken.headingMD, relativeTo: .title2)
    static let label = medium(KitToken.textMD, relativeTo: .body)
    static let body = Font.custom("PlusJakartaSans-Regular", size: KitToken.textMD, relativeTo: .body)
    static let detail = Font.custom("PlusJakartaSans-Regular", size: KitToken.textSM, relativeTo: .subheadline)
    static let caption = Font.custom("PlusJakartaSans-Regular", size: 13, relativeTo: .footnote)

    static func medium(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom("PlusJakartaSans-Medium", size: size, relativeTo: style)
    }
}

enum Palette {
    static let ink = KitToken.gray1000
    static let muted = KitToken.gray500
    static let canvas = KitToken.gray50
    static let surface = KitToken.gray0

    static let ivory = Color(hex: 0xFFFCF6)
    static let midnight = Color(hex: 0x14243F)
    static let dusk = Color(hex: 0x40567D)
    static let berry = Color(hex: 0xB82D57)
    static let watermelon = Color(hex: 0xFB6573)
    static let honey = Color(hex: 0xFFCB59)

    static let cherry = KitToken.red600
    static let blue = KitToken.blue600
    static let amber = KitToken.orange700
    static let blush = KitToken.red50
    static let sky = KitToken.blue50
    static let lilac = KitToken.purple50

    static let violetFill = KitToken.purple600
    static let actionInk = KitToken.gray900
    static let action = KitToken.yellow300
}

@MainActor extension Freshness {
    var label: String {
        switch self {
        case .fresh: "Fresh"
        case .soon: "Expiring soon"
        case .expired: "Expired"
        }
    }

    var color: Color {
        tone.text
    }

    var tone: KitTone {
        switch self {
        case .fresh: .success
        case .soon: .warning
        case .expired: .danger
        }
    }

    var marker: Color {
        switch self {
        case .fresh: Color(hex: 0x22AC64)
        case .soon: KitToken.yellow400
        case .expired: Color(hex: 0xF13F54)
        }
    }

    var icon: ImageResource {
        switch self {
        case .fresh: .iconFresh
        case .soon: .iconSoon
        case .expired: .iconExpired
        }
    }
}

struct FittingRow<Content: View>: View {
    var spacing: CGFloat = DS.itemSpacing
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: spacing, content: content)
            VStack(spacing: spacing, content: content)
        }
    }
}

enum ExpiryText {
    static func relative(_ date: Date, estimated: Bool, now: Date = .now) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        if estimated {
            switch days {
            case ..<(-1): return "\(-days) days past estimate"
            case -1: return "1 day past estimate"
            case 0: return date <= now ? "Past estimate today" : "Estimated today"
            case 1: return "Estimated tomorrow"
            default: return "Est. \(days) days left"
            }
        }
        switch days {
        case ..<(-1): return "Expired \(-days) days ago"
        case -1: return "Expired yesterday"
        case 0: return "Expires today"
        case 1: return "Expires tomorrow"
        default: return "Expires in \(days) days"
        }
    }
}

@MainActor extension FridgeItem {
    var expiryLabel: String {
        if expiresAt == nil, batch.visualRipenessScore >= 0.8, let check = batch.fruitCheck { return check }
        guard let date = effectiveExpiry else { return "No expiry date" }
        return ExpiryText.relative(date, estimated: expiresAt == nil)
    }
}

extension View {
    func fridgeActionBar<Actions: View>(@ViewBuilder _ actions: () -> Actions) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8, content: actions)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, DS.screenPadding)
                .padding(.vertical, 12)
                .background(.regularMaterial)
        }
    }

    func fridgeHeading(_ font: Font = FridgeType.title, color: Color = Palette.ink) -> some View {
        self.font(font)
            .tracking(-0.5)
            .foregroundStyle(color)
    }

    func fridgeBackground(hour: Int? = nil, framing: DaylightScene.Framing = .header, intro: Int = 5) -> some View {
        font(FridgeType.body)
            .monospacedDigit()
            .environment(\.defaultMinListRowHeight, DS.rowHeight)
            .toggleStyle(KitSwitchStyle())
            .scrollContentBackground(.hidden)
            .backgroundPreferenceValue(MascotBounds.self) { anchor in
                GeometryReader { proxy in
                    DaylightScene(hour: hour, framing: framing,
                                  mascot: framing.hasTextOverSky ? nil : anchor.map { proxy[$0] }, intro: intro)
                }
                .ignoresSafeArea(.container)
                .allowsHitTesting(false)
            }
    }

    func fridgeNavigationTitle(_ title: Text) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    title.fridgeHeading(FridgeType.medium(18, relativeTo: .headline))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .accessibilityAddTraits(.isHeader)
                }
            }
    }

    func softSurface(fill: Color = Palette.surface) -> some View {
        background {
            RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous)
                .fill(fill)
                .shadow(color: .black.opacity(0.05), radius: 3, y: 1)
        }
    }

    func card(fill: Color = Palette.surface) -> some View {
        padding(DS.cardPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(Palette.ink)
            .softSurface(fill: fill)
    }

    func cardCaption() -> some View {
        font(FridgeType.label)
            .foregroundStyle(Palette.ink)
    }
}

/// Give changing amounts a stable trailing edge. Stack at accessibility sizes.
struct GroceryLine<Details: View, Amount: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    @ViewBuilder var details: () -> Details
    @ViewBuilder var amount: () -> Amount

    var body: some View {
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.small))
            : AnyLayout(HStackLayout(spacing: DS.inset))
        layout {
            details()
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            amount()
                .monospacedDigit()
                .multilineTextAlignment(size.isAccessibilitySize ? .leading : .trailing)
                .layoutPriority(1)
        }
    }
}

struct ItemRow: View {
    let item: FridgeItem
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 10) {
            FridgeIcon(GroceryIcon.image(for: item.name, category: item.category), size: 44)
            GroceryLine {
                details
            } amount: {
                VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: DS.small) { amount }
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7)
                    .frame(width: typeSize.isAccessibilitySize ? nil : DS.amountWidth, alignment: .trailing)
            }
        }
        .frame(minHeight: DS.inventoryHeight)
        .contentShape(Rectangle())
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.name).font(FridgeType.label).foregroundStyle(Palette.ink)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            Text(item.expiryLabel).liveValue()
                .font(FridgeType.caption)
                .foregroundStyle(item.freshness == .fresh ? Palette.muted : item.freshness.color)
            if let concern = item.produceConcern {
                Text("Check now · \(concern.reason)").font(FridgeType.caption).foregroundStyle(Palette.amber)
            }
            if item.frozenAt != nil { Text("Freezer").kitBadge(.info) }
            if item.batch.zone == .pantry { Text("Pantry").kitBadge(.info) }
            if item.reserved { Label("Saved for tonight", fridgeIcon: .kitLock, size: 16).font(FridgeType.caption) }
            if let person = item.claimedBy { Label("Claimed by \(person)", fridgeIcon: .kitLock, size: 16).font(FridgeType.caption) }
        }
    }

    @ViewBuilder private var amount: some View {
        if item.quantity != nil && (item.quantity != 1 || item.unit != nil) {
            Text(item.food.amount)
                .font(FridgeType.detail.monospacedDigit())
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
        }
        if let category = item.category {
            Text(category).font(FridgeType.caption).foregroundStyle(Palette.muted)
        }
    }
}
