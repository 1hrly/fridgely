import SwiftUI

struct Daylight {
    let hour: Int
    let onboardingMascot: ImageResource
    let checkinMascot: ImageResource
    let sky: Color
    let horizon: Color
    let ridge: Color
    let hill: Color

    var night: Bool { !(6...18).contains(hour) }
    var sunPosition: CGFloat { night ? 0.85 : CGFloat(hour - 6) / 12 }

    init(hour: Int) {
        self.hour = hour
        switch hour {
        case 6...9:
            onboardingMascot = .fridgeMorning
            checkinMascot = .fridgeRise
            sky = Color(hex: 0x73CBFF)
            horizon = Color(hex: 0xEAF8FF)
            ridge = Color(hex: 0x629CFA)
            hill = Color(hex: 0xAE96FF)
        case 10...15:
            onboardingMascot = .fridgeNoon
            checkinMascot = .fridgeMidday
            sky = Color(hex: 0x84BCFF)
            horizon = Color(hex: 0xDFF2FF)
            ridge = Color(hex: 0xAB98F9)
            hill = Color(hex: 0x74ADFF)
        case 16...18:
            onboardingMascot = .fridgeEvening
            checkinMascot = .fridgeDusk
            sky = Color(hex: 0xC799FF)
            horizon = Color(hex: 0xFFAC76)
            ridge = Color(hex: 0x9E7AF2)
            hill = Color(hex: 0xF76183)
        default:
            onboardingMascot = .fridgeNight
            checkinMascot = .fridgeBedtime
            sky = Color(hex: 0x91A5F4)
            horizon = Color(hex: 0xCBB5FF)
            ridge = Color(hex: 0x9174ED)
            hill = Color(hex: 0x6F8ADA)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let light = Daylight(hour: hour)
        let horizon = framing.horizon
        ZStack {
            LinearGradient(
                colors: [light.sky, light.horizon],
                startPoint: .top, endPoint: UnitPoint(x: 0.5, y: horizon + 0.06)
            )
            skyDetails(light)
            Hills(horizon: horizon)
                .fill(light.ridge)
            Hills(horizon: horizon + 0.04)
                .fill(light.hill)
                .scaleEffect(x: -1, y: 1)
            // Quiet the sky behind the navigation bar, and the hills behind the copy.
            LinearGradient(stops: [
                .init(color: Palette.canvas.opacity(0.62), location: 0),
                .init(color: Palette.canvas.opacity(0), location: 0.16),
                .init(color: Palette.canvas.opacity(0), location: horizon - 0.01),
                .init(color: Palette.canvas.opacity(0.97), location: horizon + 0.12),
                .init(color: Palette.canvas.opacity(0.84), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            if framing.hasTextOverSky {
                Palette.canvas.opacity(0.62)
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
            // Keep the welcome sun above the skater rather than behind the board.
            let sunLevel = framing == .welcome ? 0.2 : level - 0.05
            let glow = Color(hex: light.night ? 0xFFF2BF : 0xFFDA3E)
            let highlight = light.night ? glow : Color.white
            let size = min(width * 0.21, height * 0.115)
            Image(light.night ? .iconMoon : .iconSun)
                .resizable()
                .frame(width: size, height: size)
                .foregroundStyle(glow)
                .shadow(color: glow.opacity(0.85), radius: 24)
                .position(x: width * (0.14 + progress * 0.72),
                          y: height * (sunLevel - sin(progress * .pi) * 0.12))
            Image(light.night ? .iconStars : .iconCloud)
                .resizable()
                .frame(width: light.night ? 28 : 56, height: light.night ? 28 : 56)
                .foregroundStyle(highlight)
                .opacity(framing.hasTextOverSky ? 0.24 : 0.85)
                .position(x: width * 0.1, y: height * level * 0.62)
            Image(light.night ? .iconStars : .iconCloud)
                .resizable()
                .frame(width: light.night ? 18 : 40, height: light.night ? 18 : 40)
                .foregroundStyle(highlight)
                .opacity(framing.hasTextOverSky ? 0.2 : 0.75)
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
