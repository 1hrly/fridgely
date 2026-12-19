import Foundation

nonisolated enum CookingCommand: Equatable, Sendable {
    case next, previous, repeatStep, stop
    case timer(seconds: Int, name: String)
    case cancel(String)
    case swap(String)

    init?(_ text: String) {
        let line = text.lowercased().split { $0.isWhitespace || ",!?-".contains($0) }.joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        switch line {
        case "next", "next step", "go to the next step": self = .next
        case "back", "previous", "previous step", "go back": self = .previous
        case "repeat", "repeat step", "read step", "repeat that": self = .repeatStep
        case "stop listening", "voice off": self = .stop
        default:
            for prefix in ["swap ", "replace ", "what can i swap for ", "what can i use instead of "] where line.hasPrefix(prefix) {
                self = .swap(String(line.dropFirst(prefix.count)))
                return
            }
            if line.hasPrefix("cancel "), line.contains("timer") {
                self = .cancel(Self.label(line.dropFirst(7).split(separator: " ")))
                return
            }
            guard !text.contains(" -"), !text.hasPrefix("-"), !line.hasPrefix("minus "),
                  !line.contains(" minus "), !line.contains("don't ") else { return nil }
            let words = line.split(separator: " ")
            guard words.contains("timer"), let unit = words.firstIndex(where: {
                ["minute", "minutes", "min", "second", "seconds", "sec"].contains($0)
            }), unit > 0 else { return nil }
            let separator = words[..<unit].lastIndex { ["start", "a", "set", "for", "timer"].contains($0) }
            let number = words[((separator ?? -1) + 1)..<unit]
            guard let count = Self.count(number) else { return nil }
            var seconds = words[unit].hasPrefix("m") ? count * 60 : count
            var tail = words[(unit + 1)...]
            if let extra = tail.firstIndex(where: { ["second", "seconds", "sec"].contains($0) }) {
                if tail.first == "and" { tail = tail.dropFirst() }
                guard words[unit].hasPrefix("m"), let more = Self.count(tail[..<extra]), more < 60 else { return nil }
                seconds += more
                tail = tail[(extra + 1)...]
            }
            guard seconds <= 10800 else { return nil }
            self = .timer(seconds: seconds, name: Self.label(Array(tail)))
        }
    }

    private static func count(_ words: ArraySlice<Substring>) -> Int? {
        guard !words.isEmpty else { return nil }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .spellOut
        let value = words.joined(separator: " ")
        guard !value.contains("."),
              let number = Int(value) ?? formatter.number(from: words.joined(separator: "-"))?.intValue
                ?? formatter.number(from: value)?.intValue, (1...10800).contains(number) else { return nil }
        return number
    }

    private static func label(_ words: [Substring]) -> String {
        String(words.filter { !["for", "the", "timer", "called", "named"].contains($0) }
            .joined(separator: " ").prefix(36))
    }
}
