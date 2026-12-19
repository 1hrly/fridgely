import SwiftData
import SwiftUI

struct OnboardingView: View {
    enum Step: CaseIterable {
        case welcome, scan, track, name, age, gender, checkin, notifications, done
    }

    #if IPHONE_PREVIEW
    private let steps: [Step] = [.welcome, .track, .name, .age, .gender, .checkin, .done]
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
    @State private var checkinHour = 18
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

    var body: some View {
        VStack(spacing: 0) {
            if step != .welcome && step != .done { progress }
            page
                .id(step)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .offset(x: movingBack ? -32 : 32).combined(with: .opacity),
                    removal: .opacity
                ))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .overlay(alignment: .topTrailing) {
            if replay {
                Button("Close preview", systemImage: "xmark") {
                    Haptics.tap()
                    dismiss()
                }
                    .setupIconButton()
                    .padding(.trailing, 20)
                    .padding(.top, 6)
            }
        }
        .foregroundStyle(Setup.ink)
        .tint(Setup.green)
        .background {
            LinearGradient(stops: [
                .init(color: wash, location: 0),
                .init(color: step == .welcome ? wash : Setup.paper, location: 0.28),
                .init(color: Setup.paper, location: 0.36)
            ], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
        }
        .environment(\.colorScheme, .light)
        .alert("Couldn't save your profile", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Tap Go to Dashboard to try again.")
        }
    }

    private var wash: Color {
        switch step {
        case .welcome: Setup.sunshine
        case .age: Color(hex: 0xFFF0BF)
        case .gender: Color(hex: 0xFFE6D8)
        case .checkin, .scan: Color(hex: 0xDDEFFF)
        default: Color(hex: 0xD5F7DE)
        }
    }

    private var progress: some View {
        let count = steps.count - 2
        return HStack(spacing: 16) {
            Button("Back", systemImage: "chevron.left", action: goBack)
                .setupIconButton()
                .disabled(isRequesting)
            HStack(spacing: 5) {
                ForEach(1...count, id: \.self) { index in
                    Capsule()
                        .fill(index <= position ? Setup.green : Setup.ink.opacity(0.12))
                        .frame(height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(position) of \(count)")
            if replay {
                Color.clear.frame(width: 44, height: 44)
            } else {
                Text("\(position) / \(count)")
                    .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Button(action: advance) {
                HStack(spacing: 10) {
                    Text(primaryTitle)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .padding(.leading, 18)
                    Spacer(minLength: 4)
                    if isRequesting {
                        ProgressView().tint(.white).frame(width: 44, height: 44)
                    } else {
                        Image(systemName: step == .done ? "checkmark" : "arrow.right")
                            .font(.title3.bold())
                            .foregroundStyle(Setup.ink)
                            .frame(width: 44, height: 44)
                            .background(canAdvance ? Setup.lime : .white.opacity(0.6), in: Circle())
                    }
                }
                .padding(8)
                .foregroundStyle(canAdvance ? .white : Setup.muted)
                .background(canAdvance ? Setup.ink : Setup.ink.opacity(0.1), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(SetupPressStyle())
            .disabled(!canAdvance)
            .accessibilityLabel(primaryTitle)
            .accessibilityIdentifier("primaryButton")
            if step == .notifications {
                Button("Not now") { go(to: .done) }
                    .font(.headline)
                    .frame(minHeight: 44)
                    .disabled(isRequesting)
            } else if step == .welcome {
                Label("No account needed to get started", systemImage: "lock.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Setup.muted)
            }
        }
        .frame(maxWidth: 480)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(Setup.paper)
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
                await NotificationManager.shared.requestAuthorization()
                isRequesting = false
                go(to: .done)
            }
        case .done:
            if replay { Haptics.confirm(); dismiss(); return }
            withAnimation {
                let profile = UserProfile(name: trimmedName, age: age, gender: gender ?? .undisclosed, checkinHour: checkinHour)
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
        default:
            go(to: steps[position + 1])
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
            OnboardingCheckinView(checkinHour: $checkinHour)
        case .notifications:
            OnboardingNotificationsView(checkinHour: checkinHour)
        case .done:
            OnboardingCompletionView(name: trimmedName, age: age, gender: gender ?? .undisclosed, checkinHour: checkinHour)
        }
    }
}

#Preview {
    OnboardingView()
        .modelContainer(for: [UserProfile.self, FridgeItem.self], inMemory: true)
}
