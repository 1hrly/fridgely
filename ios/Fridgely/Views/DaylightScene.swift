import SwiftUI

struct Daylight {
    let hour: Int
    let mascot: ImageResource
    let sky: Color
    let horizon: Color

    var night: Bool { !(6...18).contains(hour) }
    var sunPosition: CGFloat { night ? 0.85 : CGFloat(hour - 6) / 12 }

    init(hour: Int) {
        self.hour = hour
        switch hour {
        case 6...9:
            mascot = .fridgeMorning
            sky = Color(light: 0xD5ECEE, dark: 0x203948)
            horizon = Color(light: 0xFFF0D4, dark: 0x86655A)
        case 10...15:
            mascot = .fridgeNoon
            sky = Color(light: 0xC6E6FA, dark: 0x1B374E)
            horizon = Color(light: 0xE8FBFF, dark: 0x4F8696)
        case 16...18:
            mascot = .fridgeEvening
            sky = Color(light: 0xF1DEDF, dark: 0x3F303F)
            horizon = Color(light: 0xFFE2C3, dark: 0x9D605B)
        default:
            mascot = .fridgeNight
            sky = Color(light: 0xCAD8F0, dark: 0x131F3B)
            horizon = Color(light: 0x9EB4D7, dark: 0x3C527C)
        }
    }
}

struct DaylightScene: View {
    enum Framing {
        case welcome, onboarding, header, list

        var hasTextOverSky: Bool { self == .header || self == .list }

        // Place the horizon at the mascot's feet, or below the rows on denser screens.
        var horizon: CGFloat {
            switch self {
            case .welcome: 0.43
            case .onboarding: 0.34
            case .header: 0.26
            case .list: 0.65
            }
        }
    }

    let hour: Int
    var framing: Framing = .onboarding
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let light = Daylight(hour: hour)
        let horizon = framing.horizon
        let hill = light.night ? Color(light: 0x9AB6CE, dark: 0x344866) : Color(light: 0xA9DACC, dark: 0x275456)
        ZStack {
            LinearGradient(
                colors: [light.sky, light.horizon],
                startPoint: .top, endPoint: UnitPoint(x: 0.5, y: horizon + 0.06)
            )
            skyDetails(light)
            Hills(horizon: horizon)
                .fill(hill.opacity(0.55))
            Hills(horizon: horizon + 0.04)
                .fill(LinearGradient(
                    colors: [hill, Palette.surface, light.night ? Palette.sky : Palette.mint],
                    startPoint: .top, endPoint: .bottom
                ))
                .scaleEffect(x: -1, y: 1)
            // Quiet the sky behind the navigation bar, and the hills behind the copy.
            LinearGradient(stops: [
                .init(color: Palette.surface.opacity(0.62), location: 0),
                .init(color: Palette.surface.opacity(0), location: 0.16),
                .init(color: Palette.surface.opacity(0), location: horizon - 0.01),
                .init(color: Palette.surface.opacity(0.89), location: horizon + 0.12),
                .init(color: Palette.surface.opacity(0.32), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            if framing.hasTextOverSky {
                Palette.surface.opacity(light.night && colorScheme == .light ? 0.74 : 0.56)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: hour)
        .ignoresSafeArea(.container)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func skyDetails(_ light: Daylight) -> some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let progress = light.sunPosition
            let level = framing.horizon
            let highlight = framing.hasTextOverSky ? Color(light: 0xFFFFFF, dark: 0x567A8F) : .white
            let size = min(width * 0.21, height * 0.115)
            Image(light.night ? .iconMoon : .iconSun)
                .resizable()
                .frame(width: size, height: size)
                .foregroundStyle(highlight.opacity(0.9))
                .shadow(color: highlight.opacity(0.65), radius: 28)
                .position(x: width * (0.14 + progress * 0.72),
                          y: height * (level - 0.05 - sin(progress * .pi) * 0.12))
            Image(light.night ? .iconStars : .iconCloud)
                .resizable()
                .frame(width: light.night ? 28 : 56, height: light.night ? 28 : 56)
                .foregroundStyle(highlight.opacity(0.6))
                .position(x: width * 0.1, y: height * level * 0.62)
            Image(light.night ? .iconStars : .iconCloud)
                .resizable()
                .frame(width: light.night ? 18 : 40, height: light.night ? 18 : 40)
                .foregroundStyle(highlight.opacity(0.5))
                .position(x: width * 0.88, y: height * level * 0.53)
        }
    }
}

private struct Hills: Shape {
    var horizon: CGFloat

    var animatableData: CGFloat {
        get { horizon }
        set { horizon = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let y = h * horizon
        return Path { path in
            path.move(to: CGPoint(x: 0, y: y + h * 0.04))
            path.addCurve(
                to: CGPoint(x: w, y: y - h * 0.03),
                control1: CGPoint(x: w * 0.44, y: y + h * 0.09),
                control2: CGPoint(x: w * 0.63, y: y - h * 0.08)
            )
            path.addLine(to: CGPoint(x: w, y: h))
            path.addLine(to: CGPoint(x: 0, y: h))
            path.closeSubpath()
        }
    }
}
