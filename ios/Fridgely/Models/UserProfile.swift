import Foundation
import SwiftData

enum Gender: String, Codable, CaseIterable, Identifiable {
    case female, male, nonBinary, undisclosed

    var id: Self { self }

    var label: String {
        switch self {
        case .female: "Female"
        case .male: "Male"
        case .nonBinary: "Non-binary"
        case .undisclosed: "Prefer not to say"
        }
    }
}

@Model
final class UserProfile {
    var name: String
    var age: Int
    var gender: Gender
    var checkinHour: Int
    var remindersEnabled: Bool = true
    var createdAt: Date

    init(name: String, age: Int, gender: Gender, checkinHour: Int, createdAt: Date = .now) {
        self.name = name
        self.age = age
        self.gender = gender
        self.checkinHour = checkinHour
        self.createdAt = createdAt
    }

    var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    var checkinTimeLabel: String { Self.label(forHour: checkinHour) }

    static func label(forHour hour: Int) -> String {
        let date = Calendar.current.date(from: DateComponents(hour: hour)) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}
