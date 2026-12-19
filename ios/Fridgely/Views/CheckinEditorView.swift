import SwiftData
import SwiftUI
import UserNotifications

struct CheckinEditorView: View {
    @Binding var checkinHour: Int
    @Binding var remindersEnabled: Bool
    @Binding var smartTiming: Bool
    let learnedTime: String
    @ObservedObject private var notifications = NotificationManager.shared
    @State private var requesting = false
    @State private var showSaveError = false
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        CheckinTimePicker(checkinHour: $checkinHour, title: "Daily check-in") {
            settings.padding(.top, 16)
        }
        .onChange(of: checkinHour) { smartTiming = false }
        .fridgeActionBar {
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
            .buttonStyle(KitButtonStyle(loading: requesting))
            .disabled(requesting)
            .accessibilityLabel(requesting ? "Requesting notifications" : "Done")
            .accessibilityIdentifier("saveCheckin")
        }
        .foregroundStyle(Palette.ink)
        .fridgeBackground(hour: checkinHour, framing: .onboarding)
        .alert("Couldn't save your check-in", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Tap Done to try again.")
        }
    }

    private var settings: some View {
        VStack(spacing: 8) {
            Toggle(isOn: $smartTiming) {
                Text(smartTiming ? "Learn my routine · \(learnedTime)" : "Learn my routine")
            }
            .font(FridgeType.label)
            .tint(Palette.violetFill)
            .frame(minHeight: 44)
            Group {
                if notifications.authorization == .denied {
                    Button {
                        remindersEnabled = true
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    } label: {
                        Label("Enable reminders in Settings", fridgeIcon: .kitNotificationOffBell)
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
                        Label("Expiry reminders", fridgeIcon: .kitBell)
                    }
                    .tint(Palette.violetFill)
                }
            }
            .font(FridgeType.label)
            .frame(minHeight: 44)
            .disabled(requesting)
        }
    }
}

#Preview {
    @Previewable @State var hour = 18
    CheckinEditorView(checkinHour: $hour, remindersEnabled: .constant(false),
                      smartTiming: .constant(false), learnedTime: "6:00 PM")
}
