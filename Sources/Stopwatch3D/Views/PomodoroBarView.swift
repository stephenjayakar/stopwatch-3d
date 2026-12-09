import Stopwatch3DCore
import SwiftUI

struct PomodoroBarView: View {
    let state: PomodoroState
    let isRunning: Bool
    let soundEnabled: Bool
    let flashToken: Int
    let onToggleSound: () -> Void

    @State private var flashOpacity: Double = 0

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "timer")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(red: 0.45, green: 0.94, blue: 0.98))

                    Text("POMODORO #\(state.currentCycleNumber)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .tracking(1.1)
                        .foregroundStyle(.white.opacity(0.92))

                    if state.completedCycles > 0 {
                        HStack(spacing: 4) {
                            ForEach(0..<min(state.completedCycles, 6), id: \.self) { _ in
                                Image(systemName: "sun.max.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.36))
                            }
                            if state.completedCycles > 6 {
                                Text("+\(state.completedCycles - 6)")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.36))
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(Color(red: 1.0, green: 0.84, blue: 0.36).opacity(0.16))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(Color(red: 1.0, green: 0.84, blue: 0.36).opacity(0.35), lineWidth: 0.75)
                                )
                        )
                    }
                }

                Spacer()

                HStack(spacing: 12) {
                    Text("\(TimeFormatting.formatMMSS(state.cycleElapsed)) / 25:00")
                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.95))

                    Text("·")
                        .foregroundStyle(.white.opacity(0.4))

                    Text("\(TimeFormatting.formatMMSS(state.remainingInCycle)) left")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))

                    Button(action: onToggleSound) {
                        Image(systemName: soundEnabled ? "bell.fill" : "bell.slash")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(soundEnabled ? .white.opacity(0.85) : .white.opacity(0.45))
                            .frame(width: 24, height: 22)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .help(soundEnabled ? "Mute 25m completion chime" : "Enable 25m completion chime")
                }
            }

            GeometryReader { geo in
                let width = max(geo.size.width, 1)
                let fillWidth = max(state.progress > 0 ? 10 : 0, width * state.progress)

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(0.14))

                    // Subtle 5 / 10 / 15 / 20 minute markers
                    ForEach(1..<5, id: \.self) { tick in
                        Rectangle()
                            .fill(Color.white.opacity(0.22))
                            .frame(width: 1, height: 10)
                            .offset(x: width * (Double(tick) / 5.0) - 0.5)
                    }

                    if fillWidth > 0 {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.14, green: 0.85, blue: 0.94),
                                        Color(red: 0.42, green: 0.95, blue: 0.86),
                                        Color(red: 1.00, green: 0.86, blue: 0.40)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: min(width, fillWidth))
                            .shadow(
                                color: Color(red: 0.35, green: 0.94, blue: 0.95).opacity(isRunning ? 0.65 : 0.3),
                                radius: isRunning ? 8 : 4
                            )
                            .overlay(alignment: .trailing) {
                                Circle()
                                    .fill(Color.white.opacity(0.95))
                                    .frame(width: 7, height: 7)
                                    .padding(.trailing, 2.5)
                            }
                    }

                    if flashOpacity > 0.01 {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(red: 1.0, green: 0.92, blue: 0.56).opacity(flashOpacity * 0.7))
                    }
                }
            }
            .frame(height: 11)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(red: 0.03, green: 0.11, blue: 0.23).opacity(0.68))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.32),
                                    Color.white.opacity(0.10)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
        )
        .shadow(color: .black.opacity(0.28), radius: 18, y: 6)
        .onChange(of: flashToken) { _, _ in
            flashOpacity = 1.0
            withAnimation(.easeOut(duration: 1.1)) {
                flashOpacity = 0.0
            }
        }
    }
}
