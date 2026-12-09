import Foundation

public enum TimeFormatting {
    public static func formatHMS(_ seconds: TimeInterval) -> String {
        let clamped = max(0, seconds.isFinite ? seconds : 0)
        let wholeSeconds = Int(floor(clamped + 1e-6))
        let hours = wholeSeconds / 3600
        let minutes = (wholeSeconds % 3600) / 60
        let secs = wholeSeconds % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, secs)
    }

    public static func formatTenths(_ seconds: TimeInterval) -> String {
        let clamped = max(0, seconds.isFinite ? seconds : 0)
        let totalTenths = Int(floor(clamped * 10.0 + 1e-6))
        let tenth = totalTenths % 10
        return ".\(tenth)"
    }

    public static func formatMMSS(_ seconds: TimeInterval) -> String {
        let clamped = max(0, seconds.isFinite ? seconds : 0)
        let wholeSeconds = Int(floor(clamped + 1e-6))
        let minutes = wholeSeconds / 60
        let secs = wholeSeconds % 60
        return String(format: "%02d:%02d", minutes, secs)
    }

    public static func formatCompact(_ seconds: TimeInterval) -> String {
        let clamped = max(0, seconds.isFinite ? seconds : 0)
        let wholeSeconds = Int(floor(clamped + 1e-6))
        let hours = wholeSeconds / 3600
        let minutes = (wholeSeconds % 3600) / 60
        let secs = wholeSeconds % 60

        if hours > 0 {
            return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
        }
        if minutes > 0 {
            return "\(minutes)m"
        }
        return "\(secs)s"
    }
}

public enum TimeParser {
    public static func parse(_ input: String) -> TimeInterval? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("-") else {
            return nil
        }

        if trimmed.contains(":") {
            return parseColonSeparated(trimmed)
        }

        let lowered = trimmed.lowercased()
        if lowered.contains("h") || lowered.contains("m") || lowered.contains("s") {
            return parseUnitExpression(lowered)
        }

        if let minutes = Double(trimmed), minutes.isFinite, minutes >= 0 {
            return minutes * 60.0
        }

        return nil
    }

    private static func parseColonSeparated(_ input: String) -> TimeInterval? {
        let parts = input.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 || parts.count == 3 else {
            return nil
        }

        if parts.count == 2 {
            guard let minutes = parseNonNegativeInt(parts[0]),
                  let seconds = parseNonNegativeDouble(parts[1]),
                  seconds < 60.0 else {
                return nil
            }
            return Double(minutes) * 60.0 + seconds
        }

        guard let hours = parseNonNegativeInt(parts[0]),
              let minutes = parseNonNegativeInt(parts[1]),
              minutes < 60,
              let seconds = parseNonNegativeDouble(parts[2]),
              seconds < 60.0 else {
            return nil
        }
        return Double(hours) * 3600.0 + Double(minutes) * 60.0 + seconds
    }

    private static func parseUnitExpression(_ input: String) -> TimeInterval? {
        let compact = input.replacingOccurrences(of: " ", with: "")
        guard !compact.isEmpty else { return nil }

        let pattern = #"^(\d+(?:\.\d+)?h)?(\d+(?:\.\d+)?m)?(\d+(?:\.\d+)?s)?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: compact, range: NSRange(compact.startIndex..., in: compact)),
              match.range.location == 0,
              match.range.length == compact.utf16.count else {
            return nil
        }

        var total: TimeInterval = 0
        var matchedAny = false

        let multipliers: [(Int, TimeInterval)] = [(1, 3600.0), (2, 60.0), (3, 1.0)]
        for (groupIdx, multiplier) in multipliers {
            let range = match.range(at: groupIdx)
            guard range.location != NSNotFound,
                  let swiftRange = Range(range, in: compact) else {
                continue
            }
            let token = compact[swiftRange].dropLast()
            guard let value = Double(token), value.isFinite, value >= 0 else {
                return nil
            }
            total += value * multiplier
            matchedAny = true
        }

        return matchedAny ? total : nil
    }

    private static func parseNonNegativeInt(_ slice: Substring) -> Int? {
        guard !slice.isEmpty, slice.allSatisfy(\.isNumber) else {
            return nil
        }
        return Int(slice)
    }

    private static func parseNonNegativeDouble(_ slice: Substring) -> Double? {
        guard !slice.isEmpty, !slice.hasPrefix("-"), !slice.hasPrefix("+"),
              let value = Double(slice), value.isFinite, value >= 0 else {
            return nil
        }
        return value
    }
}
