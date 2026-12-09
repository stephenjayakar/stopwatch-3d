import AppKit
import Foundation
import Observation
import Stopwatch3DCore

@MainActor
@Observable
final class AppModel {
    enum ActiveModal: Equatable {
        case setTime
        case resetAssign(ResetPromptContext)
        case records
    }

    struct ToastState: Identifiable, Equatable {
        let id = UUID()
        let message: String
        let undoToken: ResetUndoSnapshot?
    }

    let store: RecordStore
    let engine: StopwatchEngine
    private let nowProvider: @Sendable () -> Date

    var displayedElapsed: TimeInterval
    var displayedPomodoroElapsed: TimeInterval
    var isRunning: Bool
    var todayBestDuration: TimeInterval
    var activeModal: ActiveModal?
    var toast: ToastState?
    var pomodoroFlashToken: Int = 0
    var pomodoroSoundEnabled: Bool
    var recordsRevision: Int = 0

    private var timer: Timer?
    private var toastDismissTask: Task<Void, Never>?
    private var lastLiveSyncAt: Date
    private var previousElapsedForPomodoro: TimeInterval

    init(
        store: RecordStore = RecordStore(),
        stateURL: URL? = StopwatchEngine.defaultStateURL,
        startTimer: Bool = true,
        nowProvider: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.engine = StopwatchEngine(store: store, stateURL: stateURL)
        self.nowProvider = nowProvider

        let now = nowProvider()
        let initialElapsed = engine.elapsed(at: now)
        let initialPomodoroElapsed = engine.pomodoroElapsed(at: now)
        let todayKey = LocalDayKey(date: now)

        self.displayedElapsed = initialElapsed
        self.displayedPomodoroElapsed = initialPomodoroElapsed
        self.isRunning = engine.isRunning
        self.todayBestDuration = store.record(for: todayKey)?.duration ?? 0
        self.pomodoroSoundEnabled = engine.pomodoroSoundEnabled
        self.lastLiveSyncAt = now
        self.previousElapsedForPomodoro = initialPomodoroElapsed

        if startTimer {
            let scheduled = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.tick()
                }
            }
            RunLoop.main.add(scheduled, forMode: .common)
            self.timer = scheduled
        }
    }

    var todayKey: LocalDayKey {
        LocalDayKey(date: nowProvider())
    }

    var now: Date {
        nowProvider()
    }

    var pomodoroState: PomodoroState {
        PomodoroState(totalElapsed: displayedPomodoroElapsed)
    }

    var sortedRecords: [DailyRecord] {
        _ = recordsRevision
        return store.allRecordsSortedDescending()
    }

    var summaryStats: RecordSummaryStats {
        _ = recordsRevision
        return store.stats(asOf: todayKey)
    }

    func toggleStartStop() {
        let current = nowProvider()
        engine.toggle(at: current)
        refreshFromEngine(at: current)
    }

    func openSetTime() {
        activeModal = .setTime
    }

    func openRecords() {
        activeModal = .records
    }

    func dismissModal() {
        activeModal = nil
    }

    func applySetTime(_ seconds: TimeInterval) {
        let current = nowProvider()
        engine.set(elapsed: seconds, at: current)
        activeModal = nil
        refreshFromEngine(at: current)
        showToast("Timer set to \(TimeFormatting.formatHMS(seconds))", undoToken: nil)
    }

    func requestReset() {
        let current = nowProvider()
        let action = engine.evaluateReset(at: current)
        switch action {
        case let .immediateReset(message, undoToken):
            refreshFromEngine(at: current)
            recordsRevision += 1
            showToast(message, undoToken: undoToken)
        case let .promptAssignment(context):
            refreshFromEngine(at: current)
            activeModal = .resetAssign(context)
        }
    }

    func confirmResetAssignment(_ choice: AssignmentTarget) {
        let current = nowProvider()
        let undo = engine.completeReset(choice: choice, at: current)
        activeModal = nil
        refreshFromEngine(at: current)
        recordsRevision += 1

        let message: String
        switch choice {
        case .yesterday:
            message = "Assigned \(TimeFormatting.formatHMS(undo.timerState.accumulatedElapsed)) to yesterday"
        case .today:
            message = "Assigned \(TimeFormatting.formatHMS(undo.timerState.accumulatedElapsed)) to today"
        case .discard:
            message = "Timer reset without saving"
        }
        showToast(message, undoToken: undo)
    }

    func undoLastReset() {
        guard let undo = toast?.undoToken else { return }
        engine.undoReset(undo)
        refreshFromEngine(at: nowProvider())
        recordsRevision += 1
        showToast("Reset undone", undoToken: nil)
    }

    func togglePomodoroSound() {
        engine.pomodoroSoundEnabled.toggle()
        pomodoroSoundEnabled = engine.pomodoroSoundEnabled
    }

    func saveRecord(
        originalKey: LocalDayKey?,
        newKey: LocalDayKey,
        duration: TimeInterval,
        note: String
    ) {
        let current = nowProvider()
        if let originalKey, originalKey != newKey {
            store.moveRecord(from: originalKey, to: newKey, duration: duration, note: note, now: current)
        } else {
            store.setRecord(duration: duration, note: note, for: newKey, now: current)
        }
        refreshFromEngine(at: current)
        recordsRevision += 1
    }

    func deleteRecord(for dayKey: LocalDayKey) {
        store.deleteRecord(for: dayKey)
        refreshFromEngine(at: nowProvider())
        recordsRevision += 1
    }

    func prepareForTermination() {
        timer?.invalidate()
        timer = nil
        engine.prepareForTermination(at: nowProvider())
    }

    func showToast(_ message: String, undoToken: ResetUndoSnapshot?) {
        toastDismissTask?.cancel()
        toast = ToastState(message: message, undoToken: undoToken)
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5.5))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    private func tick() {
        let current = nowProvider()
        let elapsed = engine.elapsed(at: current)
        let pomoElapsed = engine.pomodoroElapsed(at: current)
        displayedElapsed = elapsed
        displayedPomodoroElapsed = pomoElapsed
        isRunning = engine.isRunning

        if engine.isRunning {
            let state = PomodoroState(totalElapsed: pomoElapsed)
            if state.justCompletedCycle(from: previousElapsedForPomodoro) {
                pomodoroFlashToken += 1
                if pomodoroSoundEnabled {
                    NSSound(named: NSSound.Name("Glass"))?.play()
                }
            }
            if current.timeIntervalSince(lastLiveSyncAt) >= 5.0 {
                engine.syncLiveRecord(at: current)
                lastLiveSyncAt = current
                todayBestDuration = store.record(for: todayKey)?.duration ?? 0
                recordsRevision += 1
            }
        }
        previousElapsedForPomodoro = pomoElapsed
    }

    private func refreshFromEngine(at current: Date) {
        displayedElapsed = engine.elapsed(at: current)
        displayedPomodoroElapsed = engine.pomodoroElapsed(at: current)
        previousElapsedForPomodoro = displayedPomodoroElapsed
        isRunning = engine.isRunning
        todayBestDuration = store.record(for: LocalDayKey(date: current))?.duration ?? 0
    }

    static func makeDemoModel(
        elapsed: TimeInterval,
        pomodoroElapsed: TimeInterval? = nil,
        isRunning: Bool,
        populateRecords: Bool,
        includeYesterday: Bool,
        modal: ActiveModal? = nil
    ) -> AppModel {
        let fixedNow = Date(timeIntervalSince1970: 1_796_844_000) // Dec 9, 2026
        let calendar = Calendar.current
        let today = LocalDayKey(date: fixedNow, calendar: calendar)
        let store = RecordStore(fileURL: nil)

        if populateRecords {
            let sampleOffsets: [(Int, TimeInterval, String)] = [
                (0, 4_820, "Metal ocean shaders & HUD polish"),
                (-1, 6_450, "Deep work sprint"),
                (-2, 5_100, "Pomodoro focus blocks"),
                (-3, 7_215, "Architecture & persistence tests"),
                (-4, 3_620, "Morning review"),
                (-5, 4_540, "Rendering pipeline experiments"),
                (-7, 6_025, "UI layout & keyboard flow"),
                (-8, 3_210, "Code cleanup"),
                (-10, 5_640, "Prototyping Gerstner waves"),
                (-12, 2_890, "Initial brainstorm")
            ]
            for (offset, dur, note) in sampleOffsets {
                if offset == -1 && !includeYesterday {
                    continue
                }
                let day = today.addingDays(offset, calendar: calendar)
                store.setRecord(duration: dur, note: note, for: day, now: fixedNow)
            }
        }

        let model = AppModel(
            store: store,
            stateURL: nil,
            startTimer: false,
            nowProvider: { fixedNow }
        )
        model.engine.set(elapsed: elapsed, at: fixedNow, calendar: calendar)
        if isRunning {
            model.engine.start(at: fixedNow, calendar: calendar)
            let pomoTarget = pomodoroElapsed ?? elapsed
            model.engine.overridePomodoroStartDate(fixedNow.addingTimeInterval(-pomoTarget))
        }
        model.refreshFromEngine(at: fixedNow)
        model.activeModal = modal
        return model
    }
}
