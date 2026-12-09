import Foundation
import Testing
@testable import Stopwatch3DCore

@Suite("StopwatchEngine")
struct StopwatchEngineTests {
    private func makeCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func date(_ rawDay: String, hour: Int = 10, minute: Int = 0) -> Date {
        let cal = makeCalendar()
        let base = LocalDayKey(rawValue: rawDay)!.date(calendar: cal)!
        var comps = cal.dateComponents([.year, .month, .day], from: base)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return cal.date(from: comps)!
    }

    @Test("Wall-clock start, pause, resume, and set behavior")
    func startPauseSet() {
        let cal = makeCalendar()
        let store = RecordStore(fileURL: nil)
        let engine = StopwatchEngine(store: store, stateURL: nil)

        let t0 = date("2026-12-09", hour: 9)
        engine.start(at: t0, calendar: cal)
        #expect(engine.isRunning)
        #expect(engine.elapsed(at: t0.addingTimeInterval(120)) == 120)

        engine.pause(at: t0.addingTimeInterval(120), calendar: cal)
        #expect(!engine.isRunning)
        #expect(engine.elapsed(at: t0.addingTimeInterval(500)) == 120)
        #expect(store.record(for: LocalDayKey(rawValue: "2026-12-09")!)?.duration == 120)

        // Setting a time should NOT prematurely overwrite today's max before running or resetting.
        engine.set(elapsed: 1800, at: t0.addingTimeInterval(500), calendar: cal)
        #expect(engine.elapsed(at: t0.addingTimeInterval(500)) == 1800)
        #expect(store.record(for: LocalDayKey(rawValue: "2026-12-09")!)?.duration == 120)
    }

    @Test("Same-day reset records max immediately when yesterday exists and supports Undo")
    func sameDayResetAndUndo() {
        let cal = makeCalendar()
        let store = RecordStore(fileURL: nil)
        let yesterday = LocalDayKey(rawValue: "2026-12-08")!
        let today = LocalDayKey(rawValue: "2026-12-09")!
        store.setRecord(duration: 900, note: "Yesterday", for: yesterday)
        store.setRecord(duration: 600, note: "Morning", for: today)

        let engine = StopwatchEngine(store: store, stateURL: nil)
        let t0 = date("2026-12-09", hour: 11)
        engine.set(elapsed: 1500, at: t0, calendar: cal)

        let action = engine.evaluateReset(at: t0, calendar: cal)
        guard case let .immediateReset(_, undoToken) = action else {
            Issue.record("Expected immediate reset when yesterday exists")
            return
        }
        #expect(engine.elapsed(at: t0) == 0)
        #expect(store.record(for: today)?.duration == 1500)
        #expect(store.record(for: today)?.note == "Morning")

        if let undoToken {
            engine.undoReset(undoToken)
        }
        #expect(engine.elapsed(at: t0) == 1500)
        #expect(store.record(for: today)?.duration == 600)
    }

    @Test("Missing yesterday prompts assignment and assigning yesterday cleans today auto-sync")
    func missingYesterdayAssignsCleanlyWithoutPollutingToday() {
        let cal = makeCalendar()
        let store = RecordStore(fileURL: nil)
        let yesterday = LocalDayKey(rawValue: "2026-12-08")!
        let today = LocalDayKey(rawValue: "2026-12-09")!

        let engine = StopwatchEngine(store: store, stateURL: nil)
        let t0 = date("2026-12-09", hour: 10)
        engine.start(at: t0, calendar: cal)
        let t1 = t0.addingTimeInterval(2400)
        engine.syncLiveRecord(at: t1, calendar: cal)
        #expect(store.record(for: today)?.duration == 2400)

        let action = engine.evaluateReset(at: t1, calendar: cal)
        guard case let .promptAssignment(ctx) = action else {
            Issue.record("Expected promptAssignment when yesterday has no record")
            return
        }
        #expect(!engine.isRunning) // Paused while waiting for confirmation
        #expect(ctx.recommendedTarget == .yesterday)
        #expect(ctx.todayExisting == nil) // Reflects pre-session state

        let undo = engine.completeReset(choice: .yesterday, at: t1, calendar: cal)
        #expect(store.record(for: yesterday)?.duration == 2400)
        #expect(store.record(for: today) == nil)
        #expect(engine.elapsed(at: t1) == 0)

        engine.undoReset(undo)
        #expect(engine.elapsed(at: t1) == 2400)
        #expect(store.record(for: yesterday) == nil)
    }

    @Test("Overnight carry-over handles higher and lower durations without polluting today")
    func overnightCarryOver() {
        let cal = makeCalendar()
        let store = RecordStore(fileURL: nil)
        let yesterday = LocalDayKey(rawValue: "2026-12-08")!
        let today = LocalDayKey(rawValue: "2026-12-09")!
        store.setRecord(duration: 1800, note: "", for: yesterday)

        let engine = StopwatchEngine(store: store, stateURL: nil)
        let lastNight = date("2026-12-08", hour: 23, minute: 30)
        engine.start(at: lastNight, calendar: cal)
        let thisMorning = date("2026-12-09", hour: 0, minute: 30) // 3600s elapsed

        let action = engine.evaluateReset(at: thisMorning, calendar: cal)
        guard case let .promptAssignment(ctx) = action else {
            Issue.record("Expected promptAssignment for carried-over higher session")
            return
        }
        #expect(ctx.recommendedTarget == .yesterday)
        _ = engine.completeReset(choice: .yesterday, at: thisMorning, calendar: cal)
        #expect(store.record(for: yesterday)?.duration == 3600)
        #expect(store.record(for: today) == nil)

        // Now test carried-over session that is SHORTER than yesterday's record:
        let engine2 = StopwatchEngine(store: store, stateURL: nil)
        engine2.start(at: date("2026-12-08", hour: 23, minute: 50), calendar: cal)
        let shortMorning = date("2026-12-09", hour: 0, minute: 5) // 900s < 3600s
        let action2 = engine2.evaluateReset(at: shortMorning, calendar: cal)
        guard case .immediateReset = action2 else {
            Issue.record("Expected immediate reset when carried-over duration is <= yesterday")
            return
        }
        #expect(store.record(for: yesterday)?.duration == 3600)
        #expect(store.record(for: today) == nil)
    }

    @Test("Discard clears timer and reverts any auto-recorded today entry")
    func discardClearsAutoRecordedToday() {
        let cal = makeCalendar()
        let store = RecordStore(fileURL: nil)
        let today = LocalDayKey(rawValue: "2026-12-09")!
        store.setRecord(duration: 500, note: "Earlier", for: today)

        let engine = StopwatchEngine(store: store, stateURL: nil)
        let t0 = date("2026-12-09", hour: 14)
        engine.start(at: t0, calendar: cal)
        let t1 = t0.addingTimeInterval(2000)
        engine.syncLiveRecord(at: t1, calendar: cal)
        #expect(store.record(for: today)?.duration == 2000)

        guard case .promptAssignment = engine.evaluateReset(at: t1, calendar: cal) else {
            Issue.record("Expected promptAssignment because yesterday has no record")
            return
        }
        _ = engine.completeReset(choice: .discard, at: t1, calendar: cal)
        #expect(store.record(for: today)?.duration == 500)
        #expect(store.record(for: today)?.note == "Earlier")
        #expect(engine.elapsed(at: t1) == 0)
    }
}
