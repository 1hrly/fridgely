import SwiftUI

struct OnboardingCheckinView: View {
    @Binding var checkinHour: Int

    var body: some View {
        OnboardingPage(
            symbol: "clock.fill",
            title: "Pick your check-in time",
            message: "Choose a time to review what's expiring soon."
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
