import SwiftData
import SwiftUI

struct OnboardingView: View {
    enum Step: CaseIterable {
        case welcome, scan, track, name, age, gender, checkin, notifications, done

        var progressColor: Color {
            switch self {
            case .scan, .name: Palette.blue
            case .track, .gender: Palette.cherry
            case .age, .notifications: Color(hex: 0xD87000)
            case .welcome, .checkin, .done: .accentColor
            }
        }
    }

    #if IPHONE_PREVIEW
    private let steps = Step.allCases.filter { $0 != .scan }
    #else
    private let steps = Step.allCases
    #endif
    private var position: Int { steps.firstIndex(of: step) ?? 0 }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let replay: Bool
    @State private var step = Step.welcome
    @State private var name = ""
    @State private var age = 25
    @State private var gender: Gender?
    @State private var kitchen = Kitchen()
    @State private var checkinHour = 18
    @State private var wantsReminders = false
    @State private var isRequesting = false
    @State private var showSaveError = false
    @State private var movingBack = false

    init(replay: Bool = false) {
        self.replay = replay
    }

    #if DEBUG
    init(previewing step: Step) {
        replay = false
        _step = State(initialValue: step)
        _name = State(initialValue: "Rahul Sharma")
        _gender = State(initialValue: .male)
    }
    #endif

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    // Follow the sun through setup, then let the user's check-in set the light.
    private var landscapeHour: Int {
        switch step {
        case .welcome: 7
        case .scan: 8
        case .track: 9
        case .name: 10
        case .age: 14
        case .gender: 16
        case .checkin, .notifications, .done: checkinHour
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if step != .welcome && step != .done {
                progress
            } else if replay {
                closePreview.frame(maxWidth: .infinity, alignment: .trailing)
            } else if step == .welcome {
                Button("Skip tour", action: finish)
                    .font(FridgeType.label)
                    .frame(minHeight: 44)
                    .padding(.trailing, 20)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            page
                .id(step)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .offset(x: movingBack ? -32 : 32).combined(with: .opacity),
                    removal: .opacity
                ))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        .foregroundStyle(Palette.ink)
        .fridgeBackground(hour: landscapeHour, framing: step == .welcome ? .welcome : .onboarding)
        .alert("Couldn't save your profile", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try again.")
        }
    }

    private var closePreview: some View {
        Button {
            Haptics.tap()
            dismiss()
        } label: { FridgeIcon(.iconClose) }
        .accessibilityLabel("Close preview")
        .setupIconButton()
        .padding(.trailing, 20)
        .padding(.vertical, 6)
    }

    private var progress: some View {
        let count = steps.count - 2
        return HStack(spacing: 16) {
            Button(action: goBack) { FridgeIcon(.iconBack, size: 20) }
                .accessibilityLabel("Back")
                .setupIconButton()
                .disabled(isRequesting)
            HStack(spacing: 5) {
                ForEach(1...count, id: \.self) { index in
                    Capsule()
                        .fill(index <= position ? steps[index].progressColor : Palette.ink.opacity(0.1))
                        .frame(height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(position) of \(count)")
            if replay {
                closePreview
            } else {
                Text("\(position) / \(count)")
                    .font(FridgeType.caption.monospacedDigit())
                    .foregroundStyle(Palette.ink)
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, replay ? 0 : 20)
        .padding(.vertical, replay ? 0 : 6)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Button(action: advance) {
                HStack(spacing: 10) {
                    Text(primaryTitle)
                    if isRequesting {
                        FridgeIcon(.iconSoon)
                    } else {
                        FridgeIcon(step == .done ? .iconCheck : .iconNext)
                            .id(step)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(PrimaryActionStyle())
            .disabled(!canAdvance)
            .accessibilityLabel(primaryTitle)
            .accessibilityIdentifier("primaryButton")
            if step == .notifications {
                Button("Not now") { go(to: .done) }
                    .font(FridgeType.label)
                    .frame(minHeight: 44)
                    .disabled(isRequesting)
            } else if step == .welcome {
                Label("No account needed to get started", fridgeIcon: .iconLock, size: 17)
                    .font(FridgeType.caption)
                    .foregroundStyle(Palette.muted)
            }
        }
        .frame(maxWidth: 480)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var canAdvance: Bool {
        switch step {
        case .name: !trimmedName.isEmpty
        case .gender: gender != nil
        case .notifications: !isRequesting
        default: true
        }
    }

    private var primaryTitle: String {
        switch step {
        case .welcome: "Get Started"
        case .notifications: replay ? "Continue" : "Turn On Reminders"
        case .done: replay ? "Finish preview" : "Go to Dashboard"
        default: "Continue"
        }
    }

    private func go(to next: Step) {
        movingBack = (steps.firstIndex(of: next) ?? 0) < position
        if next == .done {
            Haptics.notify(.success)
        } else if movingBack {
            Haptics.tap()
        } else {
            Haptics.confirm()
        }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) { step = next }
    }

    private func goBack() {
        guard position > 0 else { return }
        go(to: steps[position - 1])
    }

    private func advance() {
        guard canAdvance else { return }
        switch step {
        case .notifications:
            if replay { go(to: .done); return }
            Haptics.tap()
            isRequesting = true
            Task {
                wantsReminders = true
                await NotificationManager.shared.requestAuthorization()
                isRequesting = false
                go(to: .done)
            }
        case .done:
            finish()
        default:
            go(to: steps[position + 1])
        }
    }

    private func finish() {
        if replay { Haptics.confirm(); dismiss(); return }
        let profile: UserProfile
        if step == .welcome {
            // Ignore any answers left over after navigating back to skip the tour.
            profile = UserProfile(name: "", age: 0, gender: .undisclosed, checkinHour: 18)
            profile.remindersEnabled = false
            profile.kitchen.smartTiming = true
        } else {
            profile = UserProfile(name: trimmedName, age: age, gender: gender ?? .undisclosed, checkinHour: checkinHour)
            profile.remindersEnabled = wantsReminders
            profile.kitchen = kitchen
        }
        withAnimation {
            modelContext.insert(profile)
            do {
                try modelContext.save()
                Haptics.confirm()
            } catch {
                modelContext.delete(profile)
                Haptics.notify(.error)
                showSaveError = true
            }
        }
    }

    @ViewBuilder
    private var page: some View {
        switch step {
        case .welcome:
            OnboardingWelcomeView()
        case .scan:
            OnboardingScanIntroView()
        case .track:
            OnboardingTrackingIntroView()
        case .name:
            OnboardingNameView(name: $name, onContinue: { if canAdvance { advance() } })
        case .age:
            OnboardingAgeView(name: trimmedName, age: $age)
        case .gender:
            OnboardingGenderView(gender: $gender)
        case .checkin:
            CheckinTimePicker(checkinHour: $checkinHour, title: "Pick your check-in time") { EmptyView() }
        case .notifications:
            OnboardingNotificationsView(checkinHour: checkinHour)
        case .done:
            OnboardingCompletionView(name: trimmedName, age: age, gender: gender ?? .undisclosed,
                                     checkinHour: checkinHour, kitchen: $kitchen)
        }
    }
}

#Preview {
    OnboardingView()
        .modelContainer(for: [UserProfile.self, FridgeItem.self], inMemory: true)
}
