import SwiftUI

struct CheckinTimePicker: View {
    @Binding var checkinHour: Int
    let title: LocalizedStringKey
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let scene = CheckinLandscape(hour: checkinHour)
            let size = min(proxy.size.width * 0.68, proxy.size.height * 0.42)
            ScrollView {
                VStack(spacing: 0) {
                    GroceryArt(mascot: scene.mascot)
                        .frame(width: size, height: size)
                        .offset(x: (0.5 - scene.sunPosition) * size * 0.27)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: checkinHour)
                    VStack(spacing: 10) {
                        Text(title)
                            .fridgeHeading()
                            .accessibilityAddTraits(.isHeader)
                        Text("When do you usually look in the fridge to plan your next meal?")
                            .font(FridgeType.body)
                            .foregroundStyle(Palette.muted)
                            .lineSpacing(4)
                            .frame(maxWidth: 330)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                    Spacer(minLength: 8)
                    Picker("Check-in time", selection: $checkinHour) {
                        ForEach(0..<24, id: \.self) { hour in
                            Text(UserProfile.label(forHour: hour)).font(FridgeType.heading).tag(hour)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: min(182, max(134, proxy.size.height * 0.26)))
                    .clipped()
                    Spacer(minLength: 12)
                    ViewThatFits(in: .horizontal) {
                        HStack { presets }
                        VStack { presets }
                    }
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    @ViewBuilder private var presets: some View {
        preset("Morning", hour: 8)
        preset("Noon", hour: 12)
        preset("Evening", hour: 18)
    }

    private func preset(_ label: String, hour: Int) -> some View {
        let selected = checkinHour == hour
        return Button {
            Haptics.tap()
            withAnimation(reduceMotion ? nil : .snappy) { checkinHour = hour }
        } label: {
            Text(label).choiceLabel(selected: selected)
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(UserProfile.label(forHour: hour))
    }
}

private struct CheckinLandscape {
    let mascot: ImageResource
    let sky: Color
    let horizon: Color
    let sunPosition: CGFloat
    let night: Bool

    init(hour: Int) {
        night = !(6...18).contains(hour)
        sunPosition = night ? 0.85 : CGFloat(hour - 6) / 12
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

// Lives behind the page chrome, not in the picker's padded scroll content.
struct DaylightScene: View {
    let hour: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let scene = CheckinLandscape(hour: hour)
            let width = geo.size.width
            let height = geo.size.height
            let progress = scene.sunPosition
            let hill = scene.night ? Color(light: 0x9AB6CE, dark: 0x344866) : Color(light: 0xA9DACC, dark: 0x275456)
            ZStack {
                LinearGradient(colors: [scene.sky, scene.horizon], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.4))
                Image(systemName: scene.night ? "moon.fill" : "circle.fill")
                    .font(.system(size: min(width * 0.19, height * 0.1)))
                    .foregroundStyle(.white.opacity(0.9))
                    .shadow(color: .white.opacity(0.65), radius: 28)
                    .position(x: width * (0.14 + progress * 0.72), y: height * (0.29 - sin(progress * .pi) * 0.12))
                Image(systemName: scene.night ? "sparkles" : "cloud.fill")
                    .font(.system(size: scene.night ? 24 : 44))
                    .foregroundStyle(.white.opacity(0.6))
                    .position(x: width * 0.1, y: height * 0.21)
                Image(systemName: scene.night ? "sparkles" : "cloud.fill")
                    .font(.system(size: scene.night ? 16 : 32))
                    .foregroundStyle(.white.opacity(0.5))
                    .position(x: width * 0.88, y: height * 0.18)
                Hills()
                    .fill(hill.opacity(0.55))
                Hills()
                    .fill(LinearGradient(
                        colors: [hill, Palette.surface, scene.night ? Palette.sky : Palette.mint],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .scaleEffect(x: -1, y: 1)
                    .offset(y: height * 0.04)
                LinearGradient(stops: [
                    .init(color: Palette.surface.opacity(0), location: 0.33),
                    .init(color: Palette.surface.opacity(0.89), location: 0.47),
                    .init(color: Palette.surface.opacity(0.42), location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: hour)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct Hills: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        return Path { path in
            path.move(to: CGPoint(x: 0, y: h * 0.38))
            path.addCurve(
                to: CGPoint(x: w, y: h * 0.31),
                control1: CGPoint(x: w * 0.44, y: h * 0.43),
                control2: CGPoint(x: w * 0.63, y: h * 0.26)
            )
            path.addLine(to: CGPoint(x: w, y: h))
            path.addLine(to: CGPoint(x: 0, y: h))
            path.closeSubpath()
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .checkin)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
