import Foundation

public struct PomodoroState: Equatable, Sendable {
    public static let defaultCycleDuration: TimeInterval = 25 * 60

    public let cycleDuration: TimeInterval
    public let totalElapsed: TimeInterval

    public init(
        totalElapsed: TimeInterval,
        cycleDuration: TimeInterval = PomodoroState.defaultCycleDuration
    ) {
        self.cycleDuration = max(1, cycleDuration)
        self.totalElapsed = max(0, totalElapsed.isFinite ? totalElapsed : 0)
    }

    public var completedCycles: Int {
        Int(floor((totalElapsed + 1e-6) / cycleDuration))
    }

    public var cycleElapsed: TimeInterval {
        let remainder = totalElapsed.truncatingRemainder(dividingBy: cycleDuration)
        return remainder < 1e-6 ? 0 : remainder
    }

    public var progress: Double {
        min(max(cycleElapsed / cycleDuration, 0), 1)
    }

    public var remainingInCycle: TimeInterval {
        max(0, cycleDuration - cycleElapsed)
    }

    public var currentCycleNumber: Int {
        completedCycles + 1
    }

    public func justCompletedCycle(from previousElapsed: TimeInterval) -> Bool {
        let prev = max(0, previousElapsed.isFinite ? previousElapsed : 0)
        guard totalElapsed > prev else { return false }
        let previousCompleted = Int(floor((prev + 1e-6) / cycleDuration))
        return completedCycles > previousCompleted
    }
}
