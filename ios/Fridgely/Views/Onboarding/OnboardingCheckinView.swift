import SwiftUI

struct CheckinTimePicker: View {
    @Binding var checkinHour: Int
    let title: LocalizedStringKey
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let scene = Daylight(hour: checkinHour)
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

#if DEBUG
#Preview {
    OnboardingView(previewing: .checkin)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
