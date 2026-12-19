import SwiftUI

struct OnboardingCheckinView: View {
    @Binding var checkinHour: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        OnboardingPage(
            title: "Pick your check-in time",
            message: "When do you usually look in the fridge to plan your next meal?",
            artHeight: 155
        ) {
            DaylightScene(hour: checkinHour)
        } accessory: {
            VStack(spacing: 8) {
                Picker("Check-in time", selection: $checkinHour) {
                    ForEach(0..<24, id: \.self) { Text(UserProfile.label(forHour: $0)).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(height: 144)
                .clipped()
                ViewThatFits(in: .horizontal) {
                    HStack { presets }
                    VStack { presets }
                }
            }
            .padding(14)
            .setupSurface()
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
            Text(label)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? Setup.lime : Setup.ink.opacity(0.06), in: Capsule())
        }
        .buttonStyle(SetupPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(UserProfile.label(forHour: hour))
    }
}

struct DaylightScene: View {
    let hour: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var night: Bool { !(6...18).contains(hour) }
    private var scene: (sky: [Color], mascot: ImageResource) {
        switch hour {
        case 6...9: ([Color(hex: 0x94DCE5), Color(hex: 0xFFEFAD)], .fridgeMorning)
        case 10...15: ([Color(hex: 0x67C1FA), Color(hex: 0xE6FAFF)], .fridgeNoon)
        case 16...18: ([Color(hex: 0xFF997D), Color(hex: 0xFFE78E)], .fridgeEvening)
        default: ([Color(hex: 0x192F57), Color(hex: 0x7286B0)], .fridgeNight)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let progress = night ? 0.65 : Double(hour - 6) / 12
            ZStack {
                LinearGradient(colors: scene.sky, startPoint: .top, endPoint: .bottom)
                Image(systemName: night ? "moon.stars.fill" : "sun.max.fill")
                    .font(.system(size: h * 0.38))
                    .foregroundStyle(night ? .white : Color(hex: 0xFFF7AC))
                    .shadow(color: .white.opacity(0.55), radius: 16)
                    .position(x: w * (0.18 + progress * 0.64), y: h * (0.55 - sin(progress * .pi) * 0.24))
                Group {
                    Image(systemName: night ? "sparkles" : "cloud.fill")
                        .position(x: w * 0.17, y: h * 0.2)
                    Image(systemName: night ? "sparkles" : "cloud.fill")
                        .position(x: w * 0.84, y: h * 0.28)
                }
                .font(.system(size: h * 0.17))
                .foregroundStyle(.white.opacity(0.8))
                Ellipse()
                    .fill(night ? Color(hex: 0x28665D) : Color(hex: 0x91CF79))
                    .frame(width: w * 1.3, height: h * 0.9)
                    .position(x: w * 0.88, y: h * 1.03)
                Ellipse()
                    .fill(night ? Setup.ink : Setup.green)
                    .frame(width: w * 1.4, height: h * 0.68)
                    .position(x: w * 0.21, y: h * 0.99)
                GroceryArt(mascot: scene.mascot)
                    .frame(width: h, height: h * 0.94)
                    .position(x: w * (progress < 0.5 ? 0.68 : 0.32), y: h * 0.52)
            }
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: hour)
        }
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .checkin)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
