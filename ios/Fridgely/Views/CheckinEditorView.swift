import SwiftData
import SwiftUI
import UserNotifications

struct CheckinEditorView: View {
    @Binding var checkinHour: Int
    @Binding var remindersEnabled: Bool
    @ObservedObject private var notifications = NotificationManager.shared
    @State private var requesting = false
    @State private var showSaveError = false
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            CheckinTimePicker(checkinHour: $checkinHour, title: "Daily check-in")
                .padding(.top, 48)
            Group {
                if notifications.authorization == .denied {
                    Button {
                        remindersEnabled = true
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    } label: {
                        Label("Enable reminders in Settings", fridgeIcon: .iconBellOff)
                    }
                } else {
                    Toggle(isOn: Binding(
                        get: { remindersEnabled && notifications.authorized },
                        set: { enabled in
                            guard enabled else { remindersEnabled = false; return }
                            requesting = true
                            Task {
                                remindersEnabled = await notifications.requestAuthorization()
                                requesting = false
                            }
                        }
                    )) {
                        Label("Expiry reminders", fridgeIcon: .iconBell)
                    }
                }
            }
            .font(FridgeType.label)
            .frame(maxWidth: 440, minHeight: 44)
            .padding(.horizontal, 28)
            .disabled(requesting)
            Button {
                do {
                    try modelContext.save()
                    Haptics.confirm()
                    dismiss()
                } catch {
                    Haptics.notify(.error)
                    showSaveError = true
                }
            } label: {
                Text("Done").frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(PrimaryActionStyle())
            .disabled(requesting)
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .foregroundStyle(Palette.ink)
        .fridgeBackground(hour: checkinHour, framing: .onboarding)
        .alert("Couldn't save your check-in", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Tap Done to try again.")
        }
    }
}

#Preview {
    @Previewable @State var hour = 18
    CheckinEditorView(checkinHour: $hour, remindersEnabled: .constant(false))
}
