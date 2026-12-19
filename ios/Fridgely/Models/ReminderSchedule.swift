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

    func expiryDate(name: String, expiry: Date, rescue: Bool = false, checkedAt: Date? = nil) -> Date? {
        let today = calendar.startOfDay(for: now)
        let last = calendar.startOfDay(for: expiry)
        guard last >= today else { return nil }
        let early = kitchen.freshness.leadDays + (repeats[name.foodKey] == nil ? 0 : 2)
        var preferred = rescue ? today : calendar.date(byAdding: .day, value: -early, to: last) ?? last
        if let trip = kitchen.trip, now < trip.start, last <= trip.end,
           let before = calendar.date(byAdding: .day, value: -1, to: trip.start) {
            preferred = min(preferred, before)
        }
        var day = max(preferred, today)
        while day <= last {
            if let trip = kitchen.trip, trip.away(on: day) {
                day = trip.end
                continue
            }
            if let date = checkin(day), date > now, date <= expiry,
               checkedAt.map({ !calendar.isDate($0, inSameDayAs: date) }) ?? true { return date }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return nil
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
