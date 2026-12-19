import SwiftUI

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
        case .soon: .orange
        case .expired: .red
        }
    }
}

extension Freshness {
    var onColor: Color {
        switch self {
        case .fresh: Color(hex: 0x7DF0B5)
        case .soon: Color(hex: 0xFFD166)
        case .expired: Color(hex: 0xFF9C9C)
        }
    }
}

struct CardColor {
    let top: Color
    let base: Color
    let bottom: Color
    let core: Color

    static let green = CardColor(top: Color(hex: 0xA6E8C8), base: Color(hex: 0x36956F), bottom: Color(hex: 0x58B58C), core: Color(hex: 0x061D15))
    static let blue = CardColor(top: Color(hex: 0xB9A6FF), base: Color(hex: 0x2E43FF), bottom: Color(hex: 0x6D7DFF), core: Color(hex: 0x05082A))
    static let copper = CardColor(top: Color(hex: 0xF6BF96), base: Color(hex: 0xC2683A), bottom: Color(hex: 0xDC8A5C), core: Color(hex: 0x1D0B05))
    static let lime = CardColor(top: Color(hex: 0xF4FFB8), base: Color(hex: 0xA3C400), bottom: Color(hex: 0xC9E03A), core: Color(hex: 0x121700))
    static let pink = CardColor(top: Color(hex: 0xFFB3D6), base: Color(hex: 0xFF2A85), bottom: Color(hex: 0xFF6AA8), core: Color(hex: 0x3A031C))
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
    func card(_ color: CardColor) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(.white)
            .background {
                LinearGradient(
                    stops: [
                        .init(color: color.top.opacity(0.9), location: 0),
                        .init(color: color.base, location: 0.36),
                        .init(color: color.base, location: 0.74),
                        .init(color: color.bottom, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .overlay {
                    GeometryReader { proxy in
                        RoundedRectangle(cornerRadius: 90, style: .continuous)
                            .fill(color.core.opacity(0.28))
                            .frame(width: proxy.size.width * 0.7, height: proxy.size.height * 0.6)
                            .position(x: proxy.size.width / 2, y: proxy.size.height * 0.6)
                            .blur(radius: min(60, proxy.size.height * 0.25))
                    }
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.06)], startPoint: .top, endPoint: .center),
                    lineWidth: 1
                )
            }
    }

    func cardCaption() -> some View {
        font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(.white.opacity(0.75))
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
            .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

struct ItemRow: View {
    let item: FridgeItem
    var isOnColor = false

    var body: some View {
        HStack(spacing: 12) {
            if isOnColor {
                Circle().fill(item.freshness.onColor).frame(width: 10, height: 10)
            } else {
                CategoryIcon(category: item.category)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(isOnColor ? Color.white : Color.primary)
                Text(item.expiryLabel)
                    .font(.caption)
                    .foregroundStyle(isOnColor ? Color.white.opacity(0.85) : item.freshness == .fresh ? Color.secondary : item.freshness.color)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if item.quantity != nil && (item.quantity != 1 || item.unit != nil) {
                    Text(item.food.amount)
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(isOnColor ? Color.white : Color.primary)
                        .contentTransition(.numericText())
                }
                if let category = item.category {
                    Text(category)
                        .font(.caption)
                        .foregroundStyle(isOnColor ? Color.white.opacity(0.8) : Color.secondary)
                }
            }
        }
        .contentShape(Rectangle())
    }
}
