import SwiftUI

struct CheckinEditorView: View {
    @Binding var checkinHour: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Picker("Check-in time", selection: $checkinHour) {
                ForEach(0..<24, id: \.self) { Text(UserProfile.label(forHour: $0)).tag($0) }
            }
            .pickerStyle(.wheel)
            .navigationTitle("Daily check-in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.height(300)])
    }
}

#Preview(traits: .fixedLayout(width: 390, height: 300)) {
    @Previewable @State var hour = 18
    CheckinEditorView(checkinHour: $hour)
}
