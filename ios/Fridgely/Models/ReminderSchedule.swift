import Foundation

nonisolated struct ReminderSchedule {
    let kitchen: Kitchen
    let hour: Int
    let now: Date
    let calendar: Calendar
    private let repeats: [String: Int]
    private let weekdayMinutes: Int
    private let weekendMinutes: Int

    init(kitchen: Kitchen, memory: KitchenMemory, hour: Int, now: Date = .now, calendar: Calendar = .current) {
        self.kitchen = kitchen
        self.hour = hour
        self.now = now
        self.calendar = calendar
        repeats = memory.wastes()
        let week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: now) }
        func minutes(weekend: Bool) -> Int {
            let day = week.first { calendar.isDateInWeekend($0) == weekend } ?? now
            return kitchen.smartTiming ? memory.decisionMinutes(on: day, fallback: hour, calendar: calendar) : hour * 60
        }
        weekdayMinutes = minutes(weekend: false)
        weekendMinutes = minutes(weekend: true)
    }

    private func checkin(_ day: Date) -> Date? {
        guard kitchen.trip?.away(on: day) != true else { return nil }
        let minutes = calendar.isDateInWeekend(day) ? weekendMinutes : weekdayMinutes
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day)
    }

    func expiryDate(name: String, expiry: Date) -> Date? {
        let today = calendar.startOfDay(for: now)
        let last = calendar.startOfDay(for: expiry)
        guard last >= today else { return nil }
        let early = kitchen.freshness.leadDays + (repeats[name.foodKey] == nil ? 0 : 2)
        var preferred = calendar.date(byAdding: .day, value: -early, to: last) ?? last
        if let trip = kitchen.trip, now < trip.start, last <= trip.end,
           let before = calendar.date(byAdding: .day, value: -1, to: trip.start) {
            preferred = min(preferred, before)
        }
        if let date = checkin(max(preferred, today)), date > now { return date }
        if let trip = kitchen.trip, trip.end > now, trip.end <= last, preferred < trip.end {
            return checkin(trip.end)
        }
        return checkin(last)
    }

    var nextRecipeDate: Date? {
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let check = checkin(day) else { continue }
            let idea = check.addingTimeInterval(-10 * 60)
            if idea > now, kitchen.trip?.away(on: idea) != true { return idea }
        }
        return nil
    }
}
