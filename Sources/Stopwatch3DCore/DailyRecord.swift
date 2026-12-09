import Foundation

public struct LocalDayKey: Hashable, Codable, Comparable, Sendable {
    public let rawValue: String

    public init(date: Date, calendar: Calendar = .current) {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 1970
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        self.rawValue = String(format: "%04d-%02d-%02d", year, month, day)
    }

    public init?(rawValue: String) {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day) else {
            return nil
        }

        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        guard let validated = gregorian.date(from: comps) else {
            return nil
        }
        let roundTrip = gregorian.dateComponents([.year, .month, .day], from: validated)
        guard roundTrip.year == year, roundTrip.month == month, roundTrip.day == day else {
            return nil
        }

        self.rawValue = String(format: "%04d-%02d-%02d", year, month, day)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let str = try container.decode(String.self)
        guard let parsed = LocalDayKey(rawValue: str) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid LocalDayKey string: \(str)"
            )
        }
        self = parsed
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public static func < (lhs: LocalDayKey, rhs: LocalDayKey) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public func date(calendar: Calendar = .current) -> Date? {
        let parts = rawValue.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return nil
        }
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        return calendar.date(from: comps)
    }

    public func addingDays(_ delta: Int, calendar: Calendar = .current) -> LocalDayKey {
        guard let base = date(calendar: calendar),
              let shifted = calendar.date(byAdding: .day, value: delta, to: base) else {
            return self
        }
        return LocalDayKey(date: shifted, calendar: calendar)
    }

    public func previousDay(calendar: Calendar = .current) -> LocalDayKey {
        addingDays(-1, calendar: calendar)
    }

    public func displayTitle(relativeTo today: LocalDayKey, calendar: Calendar = .current) -> String {
        guard let date = date(calendar: calendar) else {
            return rawValue
        }
        let yesterday = today.previousDay(calendar: calendar)
        if self == today {
            return "Today · \(Self.shortWeekdayMonthDayFormatter(calendar: calendar).string(from: date))"
        }
        if self == yesterday {
            return "Yesterday · \(Self.shortWeekdayMonthDayFormatter(calendar: calendar).string(from: date))"
        }
        return Self.fullDateFormatter(calendar: calendar).string(from: date)
    }

    public func shortLabel(calendar: Calendar = .current) -> String {
        guard let date = date(calendar: calendar) else {
            return rawValue
        }
        return Self.shortMonthDayFormatter(calendar: calendar).string(from: date)
    }

    private static func shortWeekdayMonthDayFormatter(calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, MMM d"
        return formatter
    }

    private static func fullDateFormatter(calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, MMM d, yyyy"
        return formatter
    }

    private static func shortMonthDayFormatter(calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "M/d"
        return formatter
    }
}

public struct DailyRecord: Identifiable, Codable, Equatable, Sendable {
    public var id: String { dateKey.rawValue }
    public let dateKey: LocalDayKey
    public var duration: TimeInterval
    public var note: String
    public var updatedAt: Date

    public init(
        dateKey: LocalDayKey,
        duration: TimeInterval,
        note: String = "",
        updatedAt: Date = Date()
    ) {
        self.dateKey = dateKey
        self.duration = max(0, duration)
        self.note = note
        self.updatedAt = updatedAt
    }
}
