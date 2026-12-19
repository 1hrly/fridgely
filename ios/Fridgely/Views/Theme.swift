import SwiftUI

extension Color {
    nonisolated init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

enum FridgeType {
    static let hero = medium(44, relativeTo: .largeTitle)
    static let title = medium(29, relativeTo: .title)
    static let heading = medium(21, relativeTo: .title2)
    static let label = medium(16, relativeTo: .body)
    static let body = Font.custom("PlusJakartaSans-Regular", size: 16, relativeTo: .body)
    static let detail = Font.custom("PlusJakartaSans-Regular", size: 14, relativeTo: .subheadline)
    static let caption = Font.custom("PlusJakartaSans-Regular", size: 13, relativeTo: .footnote)

    static func medium(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom("PlusJakartaSans-Medium", size: size, relativeTo: style)
    }
}

enum Palette {
    static let ink = Color(hex: 0x241F39)
    static let muted = Color(hex: 0x554F68)
    static let canvas = Color(hex: 0xFFFCF7)
    static let surface = Color.white

    static let cherry = Color(hex: 0xBC153B)
    static let blue = Color(hex: 0x204FB1)
    static let amber = Color(hex: 0x874100)
    static let blush = Color(hex: 0xFFE0E2)
    static let sky = Color(hex: 0xD8EAFF)
    static let butter = Color(hex: 0xFFEA94)
    static let lilac = Color(hex: 0xE5DBFF)

    static let violetFill = Color(hex: 0x6535D0)
    static let actionInk = Color(hex: 0x2C2034)
    static let action = LinearGradient(
        colors: [Color(hex: 0xFFE058), Color(hex: 0xFFBB32)],
        startPoint: .leading, endPoint: .trailing
    )
}

enum Freshness: String, CaseIterable, Identifiable {
    case fresh, soon, expired

    var id: Self { self }

    var label: String {
        switch self {
        case .fresh: "Fresh"
        case .soon: "Expiring soon"
        case .expired: "Expired"
        }
    }

    var color: Color {
        switch self {
        case .fresh: Color(hex: 0x087048)
        case .soon: Palette.amber
        case .expired: Palette.cherry
        }
    }

    var marker: Color {
        switch self {
        case .fresh: Color(hex: 0x22AC64)
        case .soon: Color(hex: 0xFFB71B)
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
    var spacing: CGFloat = 10
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: spacing, content: content)
            VStack(spacing: spacing, content: content)
        }
    }
}

extension FridgeItem {
    var freshness: Freshness {
        guard let expiresAt else { return .fresh }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: calendar.startOfDay(for: expiresAt)).day ?? 0
        if days < 0 { return .expired }
        return days <= 2 ? .soon : .fresh
    }

    var expiryLabel: String {
        guard let expiresAt else { return "No expiry date" }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: Calendar.current.startOfDay(for: expiresAt)).day ?? 0
        switch days {
        case ..<(-1): return "Expired \(-days) days ago"
        case -1: return "Expired yesterday"
        case 0: return "Expires today"
        case 1: return "Expires tomorrow"
        default: return "Expires in \(days) days"
        }
    }
}

extension View {
    func fridgeActionBar<Actions: View>(@ViewBuilder _ actions: () -> Actions) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8, content: actions)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.regularMaterial)
        }
    }

    func fridgeHeading(_ font: Font = FridgeType.title, color: Color = Palette.ink) -> some View {
        self.font(font)
            .tracking(-0.5)
            .foregroundStyle(color)
    }

    func fridgeBackground(hour: Int, framing: DaylightScene.Framing = .header) -> some View {
        font(FridgeType.body)
            .scrollContentBackground(.hidden)
            .background { DaylightScene(hour: hour, framing: framing) }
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
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(fill)
                .shadow(color: .black.opacity(0.045), radius: 14, y: 6)
        }
    }

    func card(fill: Color = Palette.surface) -> some View {
        padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(Palette.ink)
            .softSurface(fill: fill)
    }

    func cardCaption() -> some View {
        font(FridgeType.label)
            .foregroundStyle(Palette.ink)
    }

    func choiceLabel(selected: Bool) -> some View {
        font(FridgeType.medium(14, relativeTo: .subheadline))
            .foregroundStyle(selected ? Color.accentColor : Palette.muted)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(selected ? Palette.lilac : Palette.ink.opacity(0.055), in: Capsule())
            .overlay(alignment: .bottom) {
                if selected {
                    Circle().fill(Color.accentColor).frame(width: 4, height: 4).padding(.bottom, 4)
                }
            }
    }
}

struct PrimaryActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(FridgeType.label)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(enabled ? Palette.actionInk : Palette.muted)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(minHeight: 50)
            .background {
                Capsule().fill(Palette.ink.opacity(0.06))
                    .overlay { Capsule().fill(Palette.action).opacity(enabled ? 1 : 0) }
            }
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.78 : 1)
    }
}

struct ItemRow: View {
    let item: FridgeItem
    var compactIcon = false

    var body: some View {
        HStack(spacing: 10) {
            FridgeIcon(GroceryIcon.image(for: item.name, category: item.category), size: compactIcon ? 32 : 44)
            ViewThatFits(in: .horizontal) {
                HStack {
                    details
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) { amount }
                }
                VStack(alignment: .leading, spacing: 3) {
                    details
                    amount
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.name).font(FridgeType.label).foregroundStyle(Palette.ink)
            Text(item.expiryLabel)
                .font(FridgeType.caption)
                .foregroundStyle(item.freshness == .fresh ? Palette.muted : item.freshness.color)
            if item.frozenAt != nil { Text("Freezer").font(FridgeType.caption).foregroundStyle(Palette.blue) }
            if item.reserved { Label("Saved for tonight", fridgeIcon: .iconLock, size: 16).font(FridgeType.caption) }
            if let person = item.claimedBy { Label("Claimed by \(person)", fridgeIcon: .iconLock, size: 16).font(FridgeType.caption) }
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
