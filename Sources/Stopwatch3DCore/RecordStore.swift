import Foundation

public struct DailyChartPoint: Identifiable, Equatable, Sendable {
    public var id: String { dayKey.rawValue }
    public let dayKey: LocalDayKey
    public let duration: TimeInterval
    public let shortLabel: String

    public init(dayKey: LocalDayKey, duration: TimeInterval, shortLabel: String) {
        self.dayKey = dayKey
        self.duration = duration
        self.shortLabel = shortLabel
    }
}

public struct RecordSummaryStats: Equatable, Sendable {
    public let totalDays: Int
    public let bestRecord: DailyRecord?
    public let totalDuration: TimeInterval
    public let sevenDayAverage: TimeInterval
    public let currentStreak: Int
    public let last14Days: [DailyChartPoint]

    public init(
        totalDays: Int,
        bestRecord: DailyRecord?,
        totalDuration: TimeInterval,
        sevenDayAverage: TimeInterval,
        currentStreak: Int,
        last14Days: [DailyChartPoint]
    ) {
        self.totalDays = totalDays
        self.bestRecord = bestRecord
        self.totalDuration = totalDuration
        self.sevenDayAverage = sevenDayAverage
        self.currentStreak = currentStreak
        self.last14Days = last14Days
    }
}

private struct PersistedRecordsPayload: Codable {
    var version: Int = 1
    var records: [DailyRecord]
}

public final class RecordStore {
    public static var defaultFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("Stopwatch 3D", isDirectory: true)
            .appendingPathComponent("records.json")
    }

    public let fileURL: URL?
    private var recordsByDay: [LocalDayKey: DailyRecord] = [:]

    public init(fileURL: URL? = RecordStore.defaultFileURL) {
        self.fileURL = fileURL
        load()
    }

    public func record(for dayKey: LocalDayKey) -> DailyRecord? {
        recordsByDay[dayKey]
    }

    public func allRecordsSortedDescending() -> [DailyRecord] {
        recordsByDay.values.sorted { $0.dateKey > $1.dateKey }
    }

    @discardableResult
    public func recordMax(
        duration: TimeInterval,
        for dayKey: LocalDayKey,
        now: Date = Date()
    ) -> DailyRecord? {
        guard duration.isFinite, duration > 0 else {
            return recordsByDay[dayKey]
        }

        if let existing = recordsByDay[dayKey] {
            if duration > existing.duration {
                let updated = DailyRecord(
                    dateKey: dayKey,
                    duration: duration,
                    note: existing.note,
                    updatedAt: now
                )
                recordsByDay[dayKey] = updated
                save()
                return updated
            }
            return existing
        }

        let created = DailyRecord(
            dateKey: dayKey,
            duration: duration,
            note: "",
            updatedAt: now
        )
        recordsByDay[dayKey] = created
        save()
        return created
    }

    public func setRecord(
        duration: TimeInterval,
        note: String,
        for dayKey: LocalDayKey,
        now: Date = Date()
    ) {
        let clamped = max(0, duration.isFinite ? duration : 0)
        recordsByDay[dayKey] = DailyRecord(
            dateKey: dayKey,
            duration: clamped,
            note: note,
            updatedAt: now
        )
        save()
    }

    public func moveRecord(
        from oldKey: LocalDayKey,
        to newKey: LocalDayKey,
        duration: TimeInterval,
        note: String,
        now: Date = Date()
    ) {
        if oldKey != newKey {
            recordsByDay.removeValue(forKey: oldKey)
        }
        setRecord(duration: duration, note: note, for: newKey, now: now)
    }

    public func deleteRecord(for dayKey: LocalDayKey) {
        guard recordsByDay.removeValue(forKey: dayKey) != nil else {
            return
        }
        save()
    }

    public func snapshot() -> [LocalDayKey: DailyRecord] {
        recordsByDay
    }

    public func restoreSnapshot(_ snapshot: [LocalDayKey: DailyRecord]) {
        recordsByDay = snapshot
        save()
    }

    public func stats(
        asOf today: LocalDayKey,
        calendar: Calendar = .current
    ) -> RecordSummaryStats {
        let all = allRecordsSortedDescending()
        let positiveRecords = all.filter { $0.duration > 0 }
        let totalDays = positiveRecords.count
        let totalDuration = positiveRecords.reduce(0) { $0 + $1.duration }
        let bestRecord = positiveRecords.max { lhs, rhs in
            if lhs.duration == rhs.duration {
                return lhs.dateKey < rhs.dateKey
            }
            return lhs.duration < rhs.duration
        }

        var sevenDaySum: TimeInterval = 0
        for offset in 0..<7 {
            let key = today.addingDays(-offset, calendar: calendar)
            sevenDaySum += recordsByDay[key]?.duration ?? 0
        }
        let sevenDayAverage = sevenDaySum / 7.0

        var streak = 0
        var cursor: LocalDayKey
        if (recordsByDay[today]?.duration ?? 0) > 0 {
            cursor = today
        } else {
            cursor = today.previousDay(calendar: calendar)
        }
        while (recordsByDay[cursor]?.duration ?? 0) > 0 {
            streak += 1
            cursor = cursor.previousDay(calendar: calendar)
        }

        var last14Days: [DailyChartPoint] = []
        last14Days.reserveCapacity(14)
        for offset in stride(from: -13, through: 0, by: 1) {
            let key = today.addingDays(offset, calendar: calendar)
            last14Days.append(
                DailyChartPoint(
                    dayKey: key,
                    duration: recordsByDay[key]?.duration ?? 0,
                    shortLabel: key.shortLabel(calendar: calendar)
                )
            )
        }

        return RecordSummaryStats(
            totalDays: totalDays,
            bestRecord: bestRecord,
            totalDuration: totalDuration,
            sevenDayAverage: sevenDayAverage,
            currentStreak: streak,
            last14Days: last14Days
        )
    }

    private func load() {
        guard let fileURL, FileManager.default.fileExists(atPath: fileURL.path) else {
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let payload = try decoder.decode(PersistedRecordsPayload.self, from: data)
            var loaded: [LocalDayKey: DailyRecord] = [:]
            for record in payload.records {
                loaded[record.dateKey] = record
            }
            recordsByDay = loaded
        } catch {
            recordsByDay = [:]
        }
    }

    private func save() {
        guard let fileURL else { return }
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let payload = PersistedRecordsPayload(records: allRecordsSortedDescending())
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(payload)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Keep running even if disk write fails transiently.
        }
    }
}
