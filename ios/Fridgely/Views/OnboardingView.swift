import SwiftData
import SwiftUI

struct OnboardingView: View {
    enum Step: CaseIterable {
        case welcome, scan, track, name, age, gender, checkin, notifications, done
    }

    #if IPHONE_PREVIEW
    private let steps: [Step] = [.welcome, .name, .age, .gender, .checkin, .done]
    #else
    private let steps = Step.allCases
    #endif
    private var position: Int { steps.firstIndex(of: step) ?? 0 }

    @Environment(\.modelContext) private var modelContext
    @State private var step = Step.welcome
    @State private var name = ""
    @State private var age = 25
    @State private var gender: Gender?
    @State private var checkinHour = 18
    @State private var isRequesting = false
    @State private var showSaveError = false

    init() {}

    #if DEBUG
    init(previewing step: Step) {
        _step = State(initialValue: step)
        _name = State(initialValue: "Rahul Sharma")
        _gender = State(initialValue: .male)
    }
    #endif

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Button("Back", systemImage: "chevron.left", action: goBack)
                    .labelStyle(.iconOnly)
                    .font(.headline)
                    .opacity(canGoBack ? 1 : 0)
                    .disabled(!canGoBack)
                ProgressView(value: Double(position), total: Double(steps.count - 1))
                    .animation(.snappy, value: step)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)

            page
                .id(step)
                .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 12) {
                Button(action: advance) {
                    Text(primaryTitle)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .disabled(!canAdvance)
                .accessibilityIdentifier("primaryButton")

                Button("Not now") { go(to: .done) }
                    .foregroundStyle(.secondary)
                    .opacity(step == .notifications ? 1 : 0)
                    .disabled(step != .notifications || isRequesting)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .alert("Couldn't save your profile", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Tap Go to Dashboard to try again.")
        }
    }

    private var canGoBack: Bool { step != .welcome && step != .done }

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
        case .notifications: "Turn On Reminders"
        case .done: "Go to Dashboard"
        default: "Continue"
        }
    }

    private func go(to next: Step) {
        withAnimation(.snappy) { step = next }
    }

    private func goBack() {
        guard position > 0 else { return }
        go(to: steps[position - 1])
    }

    private func advance() {
        switch step {
        case .notifications:
            isRequesting = true
            Task {
                await NotificationManager.shared.requestAuthorization()
                isRequesting = false
                go(to: .done)
            }
        case .done:
            withAnimation {
                let profile = UserProfile(name: trimmedName, age: age, gender: gender ?? .undisclosed, checkinHour: checkinHour)
                modelContext.insert(profile)
                do {
                    try modelContext.save()
                } catch {
                    modelContext.delete(profile)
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
            OnboardingNotificationsView()
        case .done:
            OnboardingCompletionView(name: trimmedName, age: age, gender: gender ?? .undisclosed, checkinHour: checkinHour)
        }
    }
}

#Preview {
    OnboardingView()
        .modelContainer(for: [UserProfile.self, FridgeItem.self], inMemory: true)
}
