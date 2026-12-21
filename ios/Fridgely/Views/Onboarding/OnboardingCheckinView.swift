import SwiftUI

struct CheckinTimePicker<Settings: View>: View {
    @Binding var checkinHour: Int
    var title: LocalizedStringKey = "Daily check-in"
    var isOnboarding = false
    var onReselect: ((Int) -> Void)? = nil
    @ViewBuilder let settings: () -> Settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if isOnboarding {
            OnboardingPage(prompt: .checkin) {
                GroceryArt(mascot: Daylight(hour: checkinHour).onboardingMascot)
                    .phaseAnimator([false, true], trigger: checkinHour) { art, raised in
                        art.scaleEffect(raised && !reduceMotion ? 1.04 : 1, anchor: .bottom)
                    } animation: { raised in
                        raised ? .easeOut(duration: 0.12) : .spring(duration: 0.26)
                    }
            } accessory: {
                VStack(spacing: 0) { hours(wheelHeight: 146) }
            }
        } else {
            editor
        }
    }

    @ViewBuilder private func hours(wheelHeight: CGFloat) -> some View {
        Picker("Check-in time", selection: $checkinHour) {
            ForEach(0..<24, id: \.self) { hour in
                Text(UserProfile.label(forHour: hour)).font(FridgeType.heading).tag(hour)
            }
        }
        .pickerStyle(.wheel)
        .frame(height: wheelHeight)
        .clipped()
        Color.clear.frame(height: DS.itemSpacing)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 2) { presets }
            VStack(spacing: 2) { presets }
        }
        .kitSegmentedControl()
    }

    private var editor: some View {
        GeometryReader { proxy in
            let scene = Daylight(hour: checkinHour)
            let size = max(0, min(proxy.size.width * 0.64, proxy.size.height * 0.32))
            ScrollView {
                VStack(spacing: 0) {
                    GroceryArt(mascot: scene.checkinMascot)
                        .frame(width: size, height: size)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: checkinHour)
                    VStack(spacing: 10) {
                        Text(title)
                            .fridgeHeading(color: .accentColor)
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
                    hours(wheelHeight: min(182, max(134, proxy.size.height * 0.26)))
                    settings()
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, DS.screenPadding)
                .padding(.vertical, 12)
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
            if selected { onReselect?(hour) }
            withAnimation(reduceMotion ? nil : .snappy) { checkinHour = hour }
        } label: {
            Text(label).kitSegment(selected: selected)
        }
        .buttonStyle(KitPressStyle())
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
