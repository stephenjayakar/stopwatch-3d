import Foundation
import Testing
@testable import Stopwatch3DCore

@Suite("RecordStore")
struct RecordStoreTests {
    private func makeTestCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func makeDate(_ rawDay: String) -> Date {
        LocalDayKey(rawValue: rawDay)!.date(calendar: makeTestCalendar())!
    }

    @Test("recordMax stores max duration only and preserves notes")
    func maxOnlyAndNotes() {
        let store = RecordStore(fileURL: nil)
        let day = LocalDayKey(rawValue: "2026-12-09")!

        store.setRecord(duration: 1200, note: "Focus block", for: day)
        store.recordMax(duration: 900, for: day)
        #expect(store.record(for: day)?.duration == 1200)
        #expect(store.record(for: day)?.note == "Focus block")

        store.recordMax(duration: 1800, for: day)
        #expect(store.record(for: day)?.duration == 1800)
        #expect(store.record(for: day)?.note == "Focus block")

        // Manual editor can overwrite downward.
        store.setRecord(duration: 600, note: "Corrected", for: day)
        #expect(store.record(for: day)?.duration == 600)
        #expect(store.record(for: day)?.note == "Corrected")
    }

    @Test("Atomic JSON persistence round-trips cleanly")
    func persistenceRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("stopwatch3d-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("records.json")
        let d1 = LocalDayKey(rawValue: "2026-12-08")!
        let d2 = LocalDayKey(rawValue: "2026-12-09")!

        let storeA = RecordStore(fileURL: fileURL)
        storeA.setRecord(duration: 1500, note: "Pomodoro 1", for: d1)
        storeA.setRecord(duration: 3000, note: "Pomodoro 2", for: d2)

        let storeB = RecordStore(fileURL: fileURL)
        #expect(storeB.allRecordsSortedDescending().count == 2)
        #expect(storeB.record(for: d1)?.duration == 1500)
        #expect(storeB.record(for: d2)?.note == "Pomodoro 2")

        storeB.moveRecord(from: d1, to: LocalDayKey(rawValue: "2026-12-07")!, duration: 2000, note: "Moved")
        #expect(storeB.record(for: d1) == nil)
        #expect(storeB.record(for: LocalDayKey(rawValue: "2026-12-07")!)?.duration == 2000)

        storeB.deleteRecord(for: d2)
        let storeC = RecordStore(fileURL: fileURL)
        #expect(storeC.record(for: d2) == nil)
    }

    @Test("Computes summary stats, streak, and 14-day window")
    func summaryStatsCalculation() {
        let cal = makeTestCalendar()
        let store = RecordStore(fileURL: nil)
        let today = LocalDayKey(date: makeDate("2026-12-09"), calendar: cal)

        store.setRecord(duration: 1400, note: "", for: LocalDayKey(rawValue: "2026-12-08")!)
        store.setRecord(duration: 2100, note: "", for: LocalDayKey(rawValue: "2026-12-07")!)
        store.setRecord(duration: 700, note: "", for: LocalDayKey(rawValue: "2026-12-06")!)
        // Gap on Dec 5
        store.setRecord(duration: 5000, note: "Best", for: LocalDayKey(rawValue: "2026-12-04")!)

        let stats = store.stats(asOf: today, calendar: cal)
        #expect(stats.totalDays == 4)
        #expect(stats.bestRecord?.dateKey == LocalDayKey(rawValue: "2026-12-04"))
        #expect(stats.bestRecord?.duration == 5000)
        #expect(stats.currentStreak == 3) // Dec 8, 7, 6 even before today is logged
        #expect(abs(stats.sevenDayAverage - (9200.0 / 7.0)) < 1e-6)
        #expect(stats.last14Days.count == 14)
        #expect(stats.last14Days.last?.dayKey == today)
    }
}
