import SwiftUI

/// Keep the line in the bubble and the voice script together. Never read
/// personal answers or unsubmitted text aloud.
struct TourPrompt {
    let title: String
    let line: String
    let reader: ImageResource

    private init(_ title: String, _ line: String, _ reader: ImageResource) {
        self.title = title
        self.line = line
        self.reader = reader
    }

    static let scan = TourPrompt("Snap your fridge",
        "Take one photo. I’ll show you what I spotted so you can choose what to add.", .fridgeReadScan)
    static let track = TourPrompt("Waste less food",
        "The berries expire today. Tap Used to try crossing them off your list.", .fridgeReadTrack)
    static let name = TourPrompt("What's your name?",
        "Type the name you’d like me to use when I say hello.", .fridgeReadName)
    static let age = TourPrompt("How old are you?",
        "Slide the ruler to your age, or tap plus and minus to adjust it.", .fridgeReadAge)
    static let gender = TourPrompt("What's your gender?",
        "Choose an option for your profile. You can pick Prefer not to say.", .fridgeReadGender)
    static let portions = TourPrompt("Who are you cooking for?",
        "Tell me how many people you usually feed and pick a goal for your meals.", .fridgeReadPortions)
    static let food = TourPrompt("Any food preferences?",
        "Choose your diet and list any foods you want me to leave out of recipes.", .fridgeReadFood)
    static let cooking = TourPrompt("How do you cook?",
        "Pick your skill level and the appliances you have. I’ll use them to find recipes.", .fridgeReadCooking)
    static let checkin = TourPrompt("Pick your check-in time",
        "Choose the hour you usually look in the fridge to plan your next meal.", .fridgeReadCheckin)

    static func notifications(replay: Bool) -> TourPrompt {
        TourPrompt("Answer in one tap", replay
            ? "Try a reply about the spinach. This preview won’t change your reminders."
            : "Try a reply about the spinach. Then choose whether to get expiry reminders.", .fridgeReadNotifications)
    }

    static func done(replay: Bool) -> TourPrompt {
        TourPrompt("You're all set", replay
            ? "Take a look at your choices. Finishing the preview leaves your profile as it was."
            : "Review your choices. When you’re ready, go to your dashboard to save them.", .fridgeReadDone)
    }

    var script: String {
        return title + (title.hasSuffix("?") ? " " : ". ") + line
    }
}

enum TourType {
    static let ink = Color(hex: 0x053D38)
    static func headline(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .rounded) }
    static let body = Font.system(.body, design: .rounded)
    static let label = Font.system(.body, design: .rounded, weight: .semibold)
    static let detail = Font.system(.subheadline, design: .rounded)
    static let heading = Font.system(.title2, design: .rounded, weight: .bold)
}
