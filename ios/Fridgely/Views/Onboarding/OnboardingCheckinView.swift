import SwiftUI

struct OnboardingCheckinView: View {
    @Binding var checkinHour: Int

    var body: some View {
        OnboardingPage(
            symbol: "clock.fill",
            title: "Pick your check-in time",
            message: "Once a day, we'll ask about anything that's about to expire."
        ) {
            Picker("Check-in time", selection: $checkinHour) {
                ForEach(0..<24, id: \.self) { Text(UserProfile.label(forHour: $0)).tag($0) }
            }
            .pickerStyle(.wheel)
            .frame(height: 130)
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView(previewing: .checkin)
        .modelContainer(for: UserProfile.self, inMemory: true)
}
#endif
