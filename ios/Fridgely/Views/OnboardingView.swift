import SwiftData
import SwiftUI

struct OnboardingView: View {
    enum Step: CaseIterable {
        case welcome, scan, track, name, age, gender, portions, food, cooking, checkin, notifications, done

        var progressColor: Color {
            switch self {
            case .scan, .name, .portions: Palette.blue
            case .track, .gender, .food: Palette.cherry
            case .age, .cooking, .notifications: Color(hex: 0xD87000)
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
    @StateObject private var sprigIntro = TourIntro()
    @State private var step = Step.welcome
    @State private var intro = 0
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    private var stage: Int { step == .welcome && !reduceMotion && !voiceOver ? intro : 5 }
    @State private var name = ""
    @State private var age = 25
    @State private var gender: Gender?
    @State private var kitchen = Kitchen()
    @State private var skippedKitchen = false
    @State private var checkinHour = 18
    @State private var wantsReminders = false
    @State private var isRequesting = false
    @State private var showSaveError = false
    @State private var askForReplies = false
    @State private var decidedReplies = false
    @State private var movingBack = false

    private var onFinish: (() -> Void)?

    init(replay: Bool = false, onFinish: (() -> Void)? = nil) {
        self.onFinish = onFinish
        self.replay = replay
    }

    #if DEBUG || IPHONE_PREVIEW
    init(previewing step: Step) {
        replay = false
        _step = State(initialValue: step)
        _name = State(initialValue: "Rahul Sharma")
        _gender = State(initialValue: .male)
    }
    #endif

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    // Follow the sun through setup, then let the user's check-in set the light.
    private var landscapeHour: Int? {
        switch step {
        case .welcome, .scan, .track, .name, .age, .gender, .portions, .food, .cooking: nil
        case .checkin, .notifications, .done: checkinHour
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if step != .welcome && step != .done {
                progress
            } else if replay {
                HStack(spacing: DS.inset) {
                    MusicToggle()
                    closePreview
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            } else if step == .welcome {
                HStack(spacing: DS.inset) {
                    MusicToggle()
                    Button("Skip tour", action: finish)
                        .buttonStyle(KitButtonStyle(variant: .ghost))
                        .background(Palette.ivory, in: Capsule())
                        .opacity(stage == 5 ? 1 : 0)
                        .allowsHitTesting(stage == 5)
                        .accessibilityHidden(stage != 5)
                }
                .frame(height: DS.headerHeight)
                .padding(.trailing, DS.screenPadding)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            ZStack {
                page
                    .id(step)
                    .transition(.asymmetric(
                        insertion: .offset(x: reduceMotion ? 0 : (movingBack ? -18 : 18))
                            .combined(with: .opacity).animation(.easeOut(duration: 0.26).delay(0.11)),
                        removal: .opacity.animation(.easeIn(duration: 0.13))
                    ))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            footer.opacity(stage == 5 ? 1 : 0).allowsHitTesting(stage == 5)
        }
        .environmentObject(sprigIntro)
        .foregroundStyle(TourType.ink)
        .fridgeBackground(hour: landscapeHour, framing: step == .welcome ? .welcome : .tour, intro: stage)
        .onDisappear { sprigIntro.clear() }
        .onChange(of: trimmedName.isEmpty) { sprigIntro.respond(trimmedName.isEmpty ? "clearName" : "name", in: .profile) }
        .onChange(of: age) { sprigIntro.respond("age", in: .profile, settling: true) }
        .onChange(of: checkinHour) { sprigIntro.checkin(checkinHour) }
        .onChange(of: kitchen) { old, new in sprigIntro.kitchenChanged(old, new) }
        .alert("Let Sprig react with Wherearound AI?", isPresented: $askForReplies) {
            Button("Allow for this tour") {
                sprigIntro.replies.consent = TourConsent()
                sprigIntro.replies.prepare(.profile)
                advance()
            }
            Button("Not Now", role: .cancel) { advance() }
        } message: {
            Text("Cloudflare asks a third-party AI provider for playful replies to all possible choices. Your answers stay on this iPhone. You can finish setup either way.")
        }
        .task {
            #if IPHONE_PREVIEW
            let args = ProcessInfo.processInfo.arguments
            if ["-uiTesting", "-screenCheck", "-replyTimingCheck"].allSatisfy(args.contains), step == .food {
                await sprigIntro.checkTiming()
                return
            }
            if ["-uiTesting", "-screenCheck", "-reactionCheck", "-liveTourReplies"].allSatisfy(args.contains) {
                sprigIntro.replies.consent = TourConsent()
                switch step {
                case .portions, .food: sprigIntro.replies.prepare(.meals)
                case .cooking: sprigIntro.replies.prepare(.cooking)
                case .notifications: sprigIntro.replies.prepare(.routine)
                default: break
                }
            }
            #endif
            if step == .welcome { AppMusic.shared.playOpening() }
            guard stage == 0 else { intro = 5; return }
            let start = ContinuousClock.now
            for (index, delay) in [40, 380, 890, 1990, 2950].enumerated() {
                do { try await Task.sleep(until: start.advanced(by: .milliseconds(delay)), clock: .continuous) }
                catch { return }
                if index == 3 { intro = 4 }
                else {
                    let motion: Animation = index == 2
                        ? .timingCurve(0.19, 0.53, 0.32, 1, duration: 1.08)
                        : .easeInOut(duration: 0.55)
                    withAnimation(motion) { intro = index + 1 }
                }
            }
        }
        #if IPHONE_PREVIEW
        .onReceive(NotificationCenter.default.publisher(for: InteractionCheck.press)) { note in
            if ProcessInfo.processInfo.arguments.contains("-reactionCheck"),
               ProcessInfo.processInfo.arguments.contains("-uiTesting"), let index = note.object as? Int {
                switch (step, index) {
                case (.portions, 1): kitchen.people = 2
                case (.portions, 2): kitchen.people = 5
                case (.portions, 3): kitchen.goal = .budget
                case (.food, 1): kitchen.diet = .vegetarian
                case (.food, 2): kitchen.diet = .vegan
                case (.food, 3): kitchen.avoid = ["Walnuts"]
                case (.food, 4): kitchen.diet = .any
                case (.cooking, 1): kitchen.confident = true
                case (.cooking, 2): kitchen.equipment.insert(.microwave)
                case (.cooking, 3): kitchen.equipment.remove(.stovetop)
                default: break
                }
                return
            }
            guard ProcessInfo.processInfo.arguments.contains("-welcomeCheck"),
                  ProcessInfo.processInfo.arguments.contains("-uiTesting"),
                  note.object as? String == "Start", step == .welcome else { return }
            advance()
        }
        #endif
        .alert("Couldn't save your profile", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try again.")
        }
    }

    private var closePreview: some View {
        Button {
            Haptics.tap()
            sprigIntro.stop()
            dismiss()
        } label: { FridgeIcon(.kitX) }
        .accessibilityLabel("Close preview")
        .buttonStyle(KitButtonStyle(variant: .soft, uniform: true))
        .padding(.trailing, DS.screenPadding)
        .frame(height: DS.headerHeight)
    }

    private var progress: some View {
        let count = steps.count - 2
        return HStack(spacing: 16) {
            Button(action: goBack) { FridgeIcon(.kitArrowLeft, size: 20) }
                .accessibilityLabel("Back")
                .buttonStyle(KitButtonStyle(variant: .soft, uniform: true))
                .disabled(isRequesting)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                KitCircularProgress(value: Double(position), total: Double(count), color: step.progressColor)
                    .accessibilityHidden(true)
                Text("Step \(position) of \(count)").font(FridgeType.detail.monospacedDigit())
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Palette.surface.opacity(0.9), in: Capsule())
            Spacer(minLength: 0)
            MusicToggle()
            if replay { closePreview }
        }
        .padding(.leading, DS.screenPadding)
        .padding(.trailing, replay ? 0 : DS.screenPadding)
        .frame(height: DS.headerHeight)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Button(action: advance) {
                HStack(spacing: 10) {
                    Text(primaryTitle).contentTransition(.identity)
                    FridgeIcon(step == .done ? .kitCheck : .kitArrowRight)
                }
                .frame(maxWidth: .infinity, minHeight: 32)
                .animation(nil, value: primaryTitle)
            }
            .buttonStyle(KitButtonStyle(variant: step == .welcome ? .welcome : .primary, loading: isRequesting))
            .disabled(!canAdvance)
            .accessibilityLabel(primaryTitle)
            .accessibilityIdentifier("primaryButton")
            if step == .portions && kitchen.avoid.validFoodList {
                Button("Skip remaining kitchen questions") {
                    skippedKitchen = true
                    go(to: .checkin)
                    sprigIntro.respond("skip", in: .routine)
                }
                .buttonStyle(KitButtonStyle(variant: .ghost))
            } else if step == .notifications {
                Button("Not now") {
                    go(to: .done)
                    sprigIntro.respond("later", in: .routine)
                }
                    .buttonStyle(KitButtonStyle(variant: .ghost))
                    .disabled(isRequesting)
            }
        }
        .frame(maxWidth: 480)
        .padding(.horizontal, DS.screenPadding)
        .padding(.vertical, 12)
    }

    private var canAdvance: Bool {
        switch step {
        case .name: !trimmedName.isEmpty
        case .gender: gender != nil
        case .food: kitchen.avoid.validFoodList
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
        sprigIntro.clear()
        movingBack = (steps.firstIndex(of: next) ?? 0) < position
        if next == .done {
            Haptics.notify(.success)
        } else if movingBack {
            Haptics.tap()
        } else {
            Haptics.confirm()
        }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.37)) { step = next }
        if !movingBack {
            switch next {
            case .age: sprigIntro.replies.prepare(.meals)
            case .portions: sprigIntro.replies.prepare(.routine)
            case .food: sprigIntro.replies.prepare(.cooking)
            default: break
            }
        }
    }

    private func goBack() {
        guard position > 0 else { return }
        go(to: step == .checkin && skippedKitchen ? .portions : steps[position - 1])
    }

    private func advance() {
        guard canAdvance else { return }
        if step == .welcome, !decidedReplies, !ProcessInfo.processInfo.arguments.contains("-uiTesting") {
            decidedReplies = true
            askForReplies = true
            return
        }
        sprigIntro.stop()
        switch step {
        case .portions:
            skippedKitchen = false
            go(to: .food)
        case .notifications:
            if replay { go(to: .done); return }
            Haptics.tap()
            isRequesting = true
            Task {
                wantsReminders = true
                await NotificationManager.shared.requestAuthorization()
                isRequesting = false
                go(to: .done)
                sprigIntro.respond("reminders", in: .routine)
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
                onFinish?()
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
            OnboardingWelcomeView(stage: stage)
        case .scan:
            OnboardingScanIntroView()
        case .track:
            OnboardingTrackingIntroView()
        case .name:
            OnboardingNameView(name: $name, onContinue: { if canAdvance { advance() } })
        case .age:
            OnboardingAgeView(age: $age)
        case .gender:
            OnboardingGenderView(gender: $gender)
        case .portions:
            KitchenQuestion(kitchen: kitchen, scene: .portions) {
                KitchenPortions(kitchen: $kitchen)
            }
        case .food:
            KitchenQuestion(kitchen: kitchen, scene: .food) {
                KitRadioGroup(title: "Diet", selection: Binding(get: { kitchen.diet }, set: { value in
                    if value == kitchen.diet { sprigIntro.respond(String(describing: value), in: .meals) }
                    kitchen.diet = value
                }),
                              options: Diet.allCases.map { ($0.rawValue, $0) })
                FoodListField(title: "Foods to avoid (optional)", values: $kitchen.avoid)
                Text("Always check ingredients. Filters can’t verify labels or cross-contact.")
                    .font(FridgeType.detail)
                    .foregroundStyle(Palette.muted)
            }
        case .cooking:
            KitchenQuestion(kitchen: kitchen, scene: .cooking) {
                KitchenSkill(kitchen: $kitchen) {
                    sprigIntro.respond(kitchen.confident ? "confident" : "beginner", in: .cooking)
                }
                Text("Appliances").font(FridgeType.label)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: DS.cardPadding)], spacing: 0) {
                    KitchenAppliances(kitchen: $kitchen)
                }
            }
        case .checkin:
            CheckinTimePicker(checkinHour: $checkinHour, isOnboarding: true, onReselect: sprigIntro.checkin) { EmptyView() }
        case .notifications:
            OnboardingNotificationsView(checkinHour: checkinHour, replay: replay)
        case .done:
            OnboardingCompletionView(name: trimmedName, age: age, gender: gender ?? .undisclosed,
                                     checkinHour: checkinHour, kitchen: $kitchen, replay: replay)
        }
    }
}

#Preview {
    OnboardingView()
        .modelContainer(for: [UserProfile.self, FridgeItem.self], inMemory: true)
}
