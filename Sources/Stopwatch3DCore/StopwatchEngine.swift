import Foundation

public struct PersistedTimerState: Codable, Equatable, Sendable {
    public var accumulatedElapsed: TimeInterval
    public var runningStartDate: Date?
    public var pomodoroRunStartDate: Date?
    public var sessionDayKey: LocalDayKey?
    public var priorRecordForSessionDay: DailyRecord?
    public var didAutoRecordIntoSessionDay: Bool
    public var pomodoroSoundEnabled: Bool

    public init(
        accumulatedElapsed: TimeInterval = 0,
        runningStartDate: Date? = nil,
        pomodoroRunStartDate: Date? = nil,
        sessionDayKey: LocalDayKey? = nil,
        priorRecordForSessionDay: DailyRecord? = nil,
        didAutoRecordIntoSessionDay: Bool = false,
        pomodoroSoundEnabled: Bool = true
    ) {
        self.accumulatedElapsed = max(0, accumulatedElapsed)
        self.runningStartDate = runningStartDate
        self.pomodoroRunStartDate = pomodoroRunStartDate
        self.sessionDayKey = sessionDayKey
        self.priorRecordForSessionDay = priorRecordForSessionDay
        self.didAutoRecordIntoSessionDay = didAutoRecordIntoSessionDay
        self.pomodoroSoundEnabled = pomodoroSoundEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let accumulated = try container.decode(TimeInterval.self, forKey: .accumulatedElapsed)
        self.accumulatedElapsed = max(0, accumulated)
        self.runningStartDate = try container.decodeIfPresent(Date.self, forKey: .runningStartDate)
        self.pomodoroRunStartDate = try container.decodeIfPresent(Date.self, forKey: .pomodoroRunStartDate)
        self.sessionDayKey = try container.decodeIfPresent(LocalDayKey.self, forKey: .sessionDayKey)
        self.priorRecordForSessionDay = try container.decodeIfPresent(DailyRecord.self, forKey: .priorRecordForSessionDay)
        self.didAutoRecordIntoSessionDay = try container.decodeIfPresent(Bool.self, forKey: .didAutoRecordIntoSessionDay) ?? false
        self.pomodoroSoundEnabled = try container.decodeIfPresent(Bool.self, forKey: .pomodoroSoundEnabled) ?? true
    }
}

public enum AssignmentTarget: Equatable, Sendable {
    case yesterday
    case today
    case discard
}

public struct ResetPromptContext: Equatable, Sendable {
    public let elapsed: TimeInterval
    public let todayKey: LocalDayKey
    public let yesterdayKey: LocalDayKey
    public let todayExisting: DailyRecord?
    public let yesterdayExisting: DailyRecord?
    public let recommendedTarget: AssignmentTarget
    public let reason: String

    public init(
        elapsed: TimeInterval,
        todayKey: LocalDayKey,
        yesterdayKey: LocalDayKey,
        todayExisting: DailyRecord?,
        yesterdayExisting: DailyRecord?,
        recommendedTarget: AssignmentTarget,
        reason: String
    ) {
        self.elapsed = elapsed
        self.todayKey = todayKey
        self.yesterdayKey = yesterdayKey
        self.todayExisting = todayExisting
        self.yesterdayExisting = yesterdayExisting
        self.recommendedTarget = recommendedTarget
        self.reason = reason
    }
}

public struct ResetUndoSnapshot: Equatable, Sendable {
    public let timerState: PersistedTimerState
    public let recordsSnapshot: [LocalDayKey: DailyRecord]
}

public enum ResetAction: Equatable, Sendable {
    case immediateReset(toastMessage: String, undoToken: ResetUndoSnapshot?)
    case promptAssignment(ResetPromptContext)
}

public final class StopwatchEngine {
    public static var defaultStateURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("Stopwatch 3D", isDirectory: true)
            .appendingPathComponent("state.json")
    }

    public let store: RecordStore
    public let stateURL: URL?

    public private(set) var accumulatedElapsed: TimeInterval = 0
    public private(set) var runningStartDate: Date?
    public private(set) var pomodoroRunStartDate: Date?
    public private(set) var sessionDayKey: LocalDayKey?
    public private(set) var priorRecordForSessionDay: DailyRecord?
    public private(set) var didAutoRecordIntoSessionDay: Bool = false
    public var pomodoroSoundEnabled: Bool = true {
        didSet { saveState() }
    }

    public var isRunning: Bool {
        runningStartDate != nil
    }

    public init(
        store: RecordStore,
        stateURL: URL? = StopwatchEngine.defaultStateURL
    ) {
        self.store = store
        self.stateURL = stateURL
        loadState()
    }

    public func elapsed(at now: Date = Date()) -> TimeInterval {
        guard let start = runningStartDate else {
            return max(0, accumulatedElapsed)
        }
        return max(0, accumulatedElapsed + max(0, now.timeIntervalSince(start)))
    }

    public func pomodoroElapsed(at now: Date = Date()) -> TimeInterval {
        guard runningStartDate != nil, let pomoStart = pomodoroRunStartDate else {
            return 0
        }
        return max(0, now.timeIntervalSince(pomoStart))
    }

    public func start(at now: Date = Date(), calendar: Calendar = .current) {
        guard runningStartDate == nil else { return }
        if sessionDayKey == nil {
            let today = LocalDayKey(date: now, calendar: calendar)
            sessionDayKey = today
            priorRecordForSessionDay = store.record(for: today)
            didAutoRecordIntoSessionDay = false
        }
        runningStartDate = now
        pomodoroRunStartDate = now
        saveState()
    }

    public func pause(at now: Date = Date(), calendar: Calendar = .current) {
        guard let start = runningStartDate else { return }
        let total = max(0, accumulatedElapsed + max(0, now.timeIntervalSince(start)))
        accumulatedElapsed = total
        runningStartDate = nil
        pomodoroRunStartDate = nil

        let targetDay = sessionDayKey ?? LocalDayKey(date: now, calendar: calendar)
        if sessionDayKey == nil {
            sessionDayKey = targetDay
            priorRecordForSessionDay = store.record(for: targetDay)
        }
        if total > 0 {
            store.recordMax(duration: total, for: targetDay, now: now)
            didAutoRecordIntoSessionDay = true
        }
        saveState()
    }

    public func toggle(at now: Date = Date(), calendar: Calendar = .current) {
        if isRunning {
            pause(at: now, calendar: calendar)
        } else {
            start(at: now, calendar: calendar)
        }
    }

    public func set(elapsed newElapsed: TimeInterval, at now: Date = Date(), calendar: Calendar = .current) {
        let clamped = max(0, newElapsed.isFinite ? newElapsed : 0)
        accumulatedElapsed = clamped
        if runningStartDate != nil {
            runningStartDate = now
            if clamped == 0 {
                pomodoroRunStartDate = now
            }
        } else {
            pomodoroRunStartDate = nil
        }

        if clamped > 0 {
            let today = LocalDayKey(date: now, calendar: calendar)
            sessionDayKey = today
            priorRecordForSessionDay = store.record(for: today)
            didAutoRecordIntoSessionDay = false
        } else {
            sessionDayKey = nil
            priorRecordForSessionDay = nil
            didAutoRecordIntoSessionDay = false
        }
        saveState()
    }

    public func overridePomodoroStartDate(_ date: Date?) {
        pomodoroRunStartDate = date
        saveState()
    }

    public func syncLiveRecord(at now: Date = Date(), calendar: Calendar = .current) {
        let current = elapsed(at: now)
        guard current > 0 else { return }
        let targetDay = sessionDayKey ?? LocalDayKey(date: now, calendar: calendar)
        if sessionDayKey == nil {
            sessionDayKey = targetDay
            priorRecordForSessionDay = store.record(for: targetDay)
        }
        store.recordMax(duration: current, for: targetDay, now: now)
        didAutoRecordIntoSessionDay = true
        saveState()
    }

    public func evaluateReset(
        at now: Date = Date(),
        calendar: Calendar = .current
    ) -> ResetAction {
        let current = elapsed(at: now)
        let today = LocalDayKey(date: now, calendar: calendar)
        let yesterday = today.previousDay(calendar: calendar)

        if current <= 0.001 {
            accumulatedElapsed = 0
            runningStartDate = nil
            pomodoroRunStartDate = nil
            sessionDayKey = nil
            priorRecordForSessionDay = nil
            didAutoRecordIntoSessionDay = false
            saveState()
            return .immediateReset(toastMessage: "Timer cleared", undoToken: nil)
        }

        let yesterdayRecord = store.record(for: yesterday)

        // Case A: Previous day has no record yet -> freeze timer and prompt assignment.
        if yesterdayRecord == nil {
            freezeRunningTimerWithoutRecording(at: now)
            let preSessionToday = preSessionRecordForToday(today: today)
            return .promptAssignment(
                ResetPromptContext(
                    elapsed: current,
                    todayKey: today,
                    yesterdayKey: yesterday,
                    todayExisting: preSessionToday,
                    yesterdayExisting: nil,
                    recommendedTarget: .yesterday,
                    reason: "No record exists for yesterday yet."
                )
            )
        }

        // Case B: Carried-over session from an earlier calendar day.
        if let activeDay = sessionDayKey, activeDay < today {
            if activeDay == yesterday {
                let existingDuration = yesterdayRecord?.duration ?? 0
                if current > existingDuration {
                    freezeRunningTimerWithoutRecording(at: now)
                    return .promptAssignment(
                        ResetPromptContext(
                            elapsed: current,
                            todayKey: today,
                            yesterdayKey: yesterday,
                            todayExisting: store.record(for: today),
                            yesterdayExisting: yesterdayRecord,
                            recommendedTarget: .yesterday,
                            reason: "This timer started yesterday and beats yesterday's recorded max."
                        )
                    )
                } else {
                    let undo = makeUndoSnapshot(at: now)
                    clearTimerState()
                    return .immediateReset(
                        toastMessage: "Reset · Yesterday's record (\(TimeFormatting.formatHMS(existingDuration))) preserved",
                        undoToken: undo
                    )
                }
            } else {
                // Earlier than yesterday: commit max to that session day without polluting today.
                let undo = makeUndoSnapshot(at: now)
                store.recordMax(duration: current, for: activeDay, now: now)
                clearTimerState()
                return .immediateReset(
                    toastMessage: "Reset · Saved to \(activeDay.rawValue)",
                    undoToken: undo
                )
            }
        }

        // Case C: Normal same-day reset when yesterday already has a record.
        let undo = makeUndoSnapshot(at: now)
        let previousTodayMax = preSessionRecordForToday(today: today)?.duration ?? 0
        let savedToday = store.recordMax(duration: current, for: today, now: now)
        clearTimerState()

        let msg: String
        if current > previousTodayMax {
            msg = "New today max recorded: \(TimeFormatting.formatHMS(current))"
        } else {
            let kept = savedToday?.duration ?? previousTodayMax
            msg = "Reset · Today's max (\(TimeFormatting.formatHMS(kept))) preserved"
        }
        return .immediateReset(toastMessage: msg, undoToken: undo)
    }

    public func completeReset(
        choice: AssignmentTarget,
        at now: Date = Date(),
        calendar: Calendar = .current
    ) -> ResetUndoSnapshot {
        let undo = makeUndoSnapshot(at: now)
        let current = elapsed(at: now)
        let today = LocalDayKey(date: now, calendar: calendar)
        let yesterday = today.previousDay(calendar: calendar)

        switch choice {
        case .yesterday:
            restoreTodayIfAutoPolluted(today: today)
            if current > 0 {
                store.recordMax(duration: current, for: yesterday, now: now)
            }
        case .today:
            if current > 0 {
                store.recordMax(duration: current, for: today, now: now)
            }
        case .discard:
            restoreTodayIfAutoPolluted(today: today)
        }

        clearTimerState()
        return undo
    }

    public func undoReset(_ snapshot: ResetUndoSnapshot) {
        store.restoreSnapshot(snapshot.recordsSnapshot)
        accumulatedElapsed = snapshot.timerState.accumulatedElapsed
        runningStartDate = snapshot.timerState.runningStartDate
        pomodoroRunStartDate = snapshot.timerState.pomodoroRunStartDate
        sessionDayKey = snapshot.timerState.sessionDayKey
        priorRecordForSessionDay = snapshot.timerState.priorRecordForSessionDay
        didAutoRecordIntoSessionDay = snapshot.timerState.didAutoRecordIntoSessionDay
        pomodoroSoundEnabled = snapshot.timerState.pomodoroSoundEnabled
        saveState()
    }

    public func prepareForTermination(at now: Date = Date(), calendar: Calendar = .current) {
        if isRunning {
            pause(at: now, calendar: calendar)
        } else {
            saveState()
        }
    }

    private func freezeRunningTimerWithoutRecording(at now: Date) {
        if let start = runningStartDate {
            accumulatedElapsed = max(0, accumulatedElapsed + max(0, now.timeIntervalSince(start)))
            runningStartDate = nil
            pomodoroRunStartDate = nil
            saveState()
        }
    }

    private func preSessionRecordForToday(today: LocalDayKey) -> DailyRecord? {
        if didAutoRecordIntoSessionDay && sessionDayKey == today {
            return priorRecordForSessionDay
        }
        return store.record(for: today)
    }

    private func restoreTodayIfAutoPolluted(today: LocalDayKey) {
        guard didAutoRecordIntoSessionDay, sessionDayKey == today else { return }
        if let prior = priorRecordForSessionDay {
            store.setRecord(duration: prior.duration, note: prior.note, for: today, now: prior.updatedAt)
        } else {
            store.deleteRecord(for: today)
        }
    }

    private func makeUndoSnapshot(at now: Date) -> ResetUndoSnapshot {
        let timerSnapshot = PersistedTimerState(
            accumulatedElapsed: elapsed(at: now),
            runningStartDate: nil,
            pomodoroRunStartDate: nil,
            sessionDayKey: sessionDayKey,
            priorRecordForSessionDay: priorRecordForSessionDay,
            didAutoRecordIntoSessionDay: didAutoRecordIntoSessionDay,
            pomodoroSoundEnabled: pomodoroSoundEnabled
        )
        return ResetUndoSnapshot(
            timerState: timerSnapshot,
            recordsSnapshot: store.snapshot()
        )
    }

    private func clearTimerState() {
        accumulatedElapsed = 0
        runningStartDate = nil
        pomodoroRunStartDate = nil
        sessionDayKey = nil
        priorRecordForSessionDay = nil
        didAutoRecordIntoSessionDay = false
        saveState()
    }

    private func loadState() {
        guard let stateURL, FileManager.default.fileExists(atPath: stateURL.path) else {
            return
        }
        do {
            let data = try Data(contentsOf: stateURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let state = try decoder.decode(PersistedTimerState.self, from: data)
            self.accumulatedElapsed = max(0, state.accumulatedElapsed)
            self.runningStartDate = state.runningStartDate
            self.pomodoroRunStartDate = state.pomodoroRunStartDate
            self.sessionDayKey = state.sessionDayKey
            self.priorRecordForSessionDay = state.priorRecordForSessionDay
            self.didAutoRecordIntoSessionDay = state.didAutoRecordIntoSessionDay
            self.pomodoroSoundEnabled = state.pomodoroSoundEnabled
        } catch {
            // Fall back cleanly to default zeroed state.
        }
    }

    private func saveState() {
        guard let stateURL else { return }
        do {
            let directory = stateURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let state = PersistedTimerState(
                accumulatedElapsed: accumulatedElapsed,
                runningStartDate: runningStartDate,
                pomodoroRunStartDate: pomodoroRunStartDate,
                sessionDayKey: sessionDayKey,
                priorRecordForSessionDay: priorRecordForSessionDay,
                didAutoRecordIntoSessionDay: didAutoRecordIntoSessionDay,
                pomodoroSoundEnabled: pomodoroSoundEnabled
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(state)
            try data.write(to: stateURL, options: .atomic)
        } catch {
            // Keep running even if disk write fails transiently.
        }
    }
}
