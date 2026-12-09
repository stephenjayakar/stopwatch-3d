import Testing
@testable import Stopwatch3DCore

@Suite("PomodoroState")
struct PomodoroStateTests {
    @Test("Zero and mid-cycle progress")
    func zeroAndMidCycle() {
        let zero = PomodoroState(totalElapsed: 0)
        #expect(zero.completedCycles == 0)
        #expect(zero.currentCycleNumber == 1)
        #expect(zero.cycleElapsed == 0)
        #expect(zero.remainingInCycle == 1500)
        #expect(zero.progress == 0)

        let mid = PomodoroState(totalElapsed: 750)
        #expect(mid.completedCycles == 0)
        #expect(mid.currentCycleNumber == 1)
        #expect(mid.cycleElapsed == 750)
        #expect(mid.remainingInCycle == 750)
        #expect(abs(mid.progress - 0.5) < 1e-6)
    }

    @Test("Exact multiples and cycle wrapping")
    func wrappingAndMultiples() {
        let exactOne = PomodoroState(totalElapsed: 1500)
        #expect(exactOne.completedCycles == 1)
        #expect(exactOne.currentCycleNumber == 2)
        #expect(exactOne.cycleElapsed == 0)
        #expect(exactOne.remainingInCycle == 1500)

        let twoAndHalf = PomodoroState(totalElapsed: 3750)
        #expect(twoAndHalf.completedCycles == 2)
        #expect(twoAndHalf.currentCycleNumber == 3)
        #expect(twoAndHalf.cycleElapsed == 750)
        #expect(abs(twoAndHalf.progress - 0.5) < 1e-6)
    }

    @Test("Detects crossing 25-minute boundaries")
    func boundaryDetection() {
        let before = 1499.8
        let after = 1500.2
        let state = PomodoroState(totalElapsed: after)
        #expect(state.justCompletedCycle(from: before))
        #expect(!state.justCompletedCycle(from: 1500.0))
        #expect(!PomodoroState(totalElapsed: 1499.0).justCompletedCycle(from: 1498.5))
    }
}
