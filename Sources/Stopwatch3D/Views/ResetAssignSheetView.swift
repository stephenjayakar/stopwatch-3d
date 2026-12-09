import Stopwatch3DCore
import SwiftUI

struct ResetAssignSheetView: View {
    let context: ResetPromptContext
    let onChoose: (AssignmentTarget) -> Void
    let onCancel: () -> Void

    var body: some View {
        OceanModalCard(width: 450) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Assign Recorded Time", systemImage: "calendar.badge.clock")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(context.reason)
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    Spacer()
                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 26, height: 26)
                            .background(Color.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("CURRENT TIMER")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(1.0)
                            .foregroundStyle(.white.opacity(0.55))
                        Text(TimeFormatting.formatHMS(context.elapsed))
                            .font(.system(size: 32, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(red: 0.45, green: 0.95, blue: 0.96))
                    }
                    Spacer()
                    let cycles = PomodoroState(totalElapsed: context.elapsed).completedCycles
                    if cycles > 0 {
                        Label("\(cycles) Pomodoro\(cycles == 1 ? "" : "s")", systemImage: "sun.max.fill")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(red: 1.0, green: 0.85, blue: 0.38))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color(red: 1.0, green: 0.85, blue: 0.38).opacity(0.15), in: Capsule())
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.black.opacity(0.28))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                        )
                )

                VStack(spacing: 9) {
                    optionButton(
                        title: "Assign to \(context.yesterdayKey.displayTitle(relativeTo: context.todayKey))",
                        subtitle: yesterdaySubtitle,
                        shortcut: context.recommendedTarget == .yesterday ? "Return · Y" : "Y",
                        highlighted: context.recommendedTarget == .yesterday,
                        destructive: false
                    ) {
                        onChoose(.yesterday)
                    }

                    optionButton(
                        title: "Assign to \(context.todayKey.displayTitle(relativeTo: context.todayKey))",
                        subtitle: todaySubtitle,
                        shortcut: "T",
                        highlighted: context.recommendedTarget == .today,
                        destructive: false
                    ) {
                        onChoose(.today)
                    }

                    optionButton(
                        title: "Reset Without Saving",
                        subtitle: "Clears timer to 00:00:00 without updating daily records",
                        shortcut: "D",
                        highlighted: false,
                        destructive: true
                    ) {
                        onChoose(.discard)
                    }
                }

                HStack {
                    Text("Each day stores the maximum recorded duration.")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    Button("Cancel (Esc)", action: onCancel)
                        .buttonStyle(OceanSecondaryButtonStyle())
                }
            }
            .padding(22)
        }
    }

    private var yesterdaySubtitle: String {
        if let existing = context.yesterdayExisting {
            let maxResult = max(existing.duration, context.elapsed)
            return "Existing: \(TimeFormatting.formatHMS(existing.duration)) → Max will be \(TimeFormatting.formatHMS(maxResult))"
        }
        return "No record yet · Sets yesterday to \(TimeFormatting.formatHMS(context.elapsed))"
    }

    private var todaySubtitle: String {
        if let existing = context.todayExisting {
            let maxResult = max(existing.duration, context.elapsed)
            return "Existing: \(TimeFormatting.formatHMS(existing.duration)) → Max will be \(TimeFormatting.formatHMS(maxResult))"
        }
        return "Sets today to \(TimeFormatting.formatHMS(context.elapsed))"
    }

    private func optionButton(
        title: String,
        subtitle: String,
        shortcut: String,
        highlighted: Bool,
        destructive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundStyle(
                            destructive
                                ? Color(red: 1.0, green: 0.62, blue: 0.58)
                                : .white
                        )
                    Text(subtitle)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.68))
                }
                Spacer()
                Text(shortcut)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(highlighted ? Color(red: 0.02, green: 0.14, blue: 0.24) : .white.opacity(0.85))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(
                                highlighted
                                    ? Color(red: 0.40, green: 0.94, blue: 0.96)
                                    : Color.white.opacity(0.14)
                            )
                    )
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        highlighted
                            ? Color(red: 0.18, green: 0.65, blue: 0.85).opacity(0.32)
                            : Color.white.opacity(0.08)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                highlighted
                                    ? Color(red: 0.42, green: 0.94, blue: 0.96).opacity(0.65)
                                    : Color.white.opacity(0.12),
                                lineWidth: 1
                            )
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
