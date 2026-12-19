import SwiftUI

struct CheckinEditorView: View {
    @Binding var checkinHour: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            CheckinTimePicker(checkinHour: $checkinHour, title: "Daily check-in")
                .padding(.top, 48)
            Button {
                Haptics.confirm()
                dismiss()
            } label: {
                Text("Done").frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(PrimaryActionStyle())
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .foregroundStyle(Palette.ink)
        .fridgeBackground(hour: checkinHour, framing: .onboarding)
    }
}

#Preview {
    @Previewable @State var hour = 18
    CheckinEditorView(checkinHour: $hour)
}
