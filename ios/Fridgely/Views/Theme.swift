import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    init(light: UInt32, dark: UInt32) {
        let day = UIColor(Color(hex: light))
        let night = UIColor(Color(hex: dark))
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? night : day })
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
    static let ink = Color(light: 0x28474D, dark: 0xEBF6F4)
    static let muted = Color(light: 0x536B72, dark: 0xB4CBCD)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1C2D32)
    static let mint = Color(light: 0xDBF4EB, dark: 0x183A36)
    static let sky = Color(light: 0xE4F2FB, dark: 0x1C3243)
    static let actionInk = Color(hex: 0x17494C)
    static let heading = LinearGradient(
        colors: [Color(light: 0x197669, dark: 0x91DECA), Color(light: 0x446D94, dark: 0xAACEF7)],
        startPoint: .leading, endPoint: .trailing
    )
    static let canvas = LinearGradient(
        colors: [mint, Color(light: 0xF0F8FB, dark: 0x14242D), Color(light: 0xF8FAFA, dark: 0x101B20)],
        startPoint: .topLeading, endPoint: UnitPoint(x: 0.48, y: 0.84)
    )
    static let highlight = LinearGradient(colors: [mint, sky], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let action = LinearGradient(
        colors: [Color(hex: 0xA4E4CD), Color(hex: 0xB1DFEF)],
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
        case .fresh: .accentColor
        case .soon: Color(light: 0x95562E, dark: 0xF5C494)
        case .expired: Color(light: 0xB14953, dark: 0xFFADB1)
        }
    }

    var marker: Color {
        switch self {
        case .fresh: Color(hex: 0x62BBA3)
        case .soon: Color(hex: 0xE6AE74)
        case .expired: Color(hex: 0xDC8189)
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
    func fridgeHeading(_ font: Font = FridgeType.title) -> some View {
        self.font(font)
            .tracking(-0.5)
            .foregroundStyle(Palette.heading)
    }

    func fridgeBackground() -> some View {
        font(FridgeType.body)
            .scrollContentBackground(.hidden)
            .background(Palette.canvas.ignoresSafeArea())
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

    func softSurface(highlighted: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return background {
            shape.fill(Palette.surface)
                .overlay { shape.fill(Palette.highlight).opacity(highlighted ? 1 : 0) }
                .shadow(color: .black.opacity(0.045), radius: 14, y: 6)
        }
    }

    func card(highlighted: Bool = false) -> some View {
        padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(Palette.ink)
            .softSurface(highlighted: highlighted)
    }

    func cardCaption() -> some View {
        font(FridgeType.label)
            .foregroundStyle(Palette.ink)
    }

    func choiceLabel(selected: Bool) -> some View {
        font(FridgeType.medium(14, relativeTo: .subheadline))
            .foregroundStyle(selected ? Palette.ink : Palette.muted)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(selected ? Palette.mint : Palette.ink.opacity(0.045), in: Capsule())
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

struct CategoryIcon: View {
    let category: String?

    private var symbol: String {
        switch category {
        case "Produce": "carrot.fill"
        case "Dairy": "drop.fill"
        case "Meat & fish": "fish.fill"
        case "Leftovers": "takeoutbag.and.cup.and.straw.fill"
        case "Drinks": "cup.and.saucer.fill"
        default: "basket.fill"
        }
    }

    var body: some View {
        Image(systemName: symbol)
            .font(.title3)
            .foregroundStyle(Color.accentColor)
            .frame(width: 44, height: 44)
            .background(Palette.mint, in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

struct ItemRow: View {
    let item: FridgeItem
    var compactIcon = false

    var body: some View {
        HStack(spacing: 12) {
            if compactIcon {
                Circle().fill(item.freshness.marker).frame(width: 9, height: 9)
            } else {
                CategoryIcon(category: item.category)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(FridgeType.label)
                    .foregroundStyle(Palette.ink)
                Text(item.expiryLabel)
                    .font(FridgeType.caption)
                    .foregroundStyle(item.freshness == .fresh ? Palette.muted : item.freshness.color)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if item.quantity != nil && (item.quantity != 1 || item.unit != nil) {
                    Text(item.food.amount)
                        .font(FridgeType.detail.monospacedDigit())
                        .foregroundStyle(Palette.ink)
                        .contentTransition(.numericText())
                }
                if let category = item.category {
                    Text(category)
                        .font(FridgeType.caption)
                        .foregroundStyle(Palette.muted)
                }
            }
        }
        .contentShape(Rectangle())
    }
}
