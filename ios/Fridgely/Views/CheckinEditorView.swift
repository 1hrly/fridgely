import SwiftUI

struct CheckinEditorView: View {
    @Binding var checkinHour: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                DaylightScene(hour: checkinHour)
                    .frame(maxWidth: 420, maxHeight: 152)
                    .padding(.horizontal)
                Picker("Check-in time", selection: $checkinHour) {
                    ForEach(0..<24, id: \.self) { Text(UserProfile.label(forHour: $0)).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(height: 164)
                .clipped()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .fridgeBackground()
            .fridgeNavigationTitle(Text("Daily check-in"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        Haptics.confirm()
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.height(380)])
    }
}

#Preview(traits: .fixedLayout(width: 390, height: 380)) {
    @Previewable @State var hour = 18
    CheckinEditorView(checkinHour: $hour)
}
