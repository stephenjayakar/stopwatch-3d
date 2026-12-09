import Stopwatch3DCore
import SwiftUI

struct OceanModalCard<Content: View>: View {
    let width: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(width: width)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(red: 0.035, green: 0.115, blue: 0.235).opacity(0.90))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.36),
                                        Color(red: 0.35, green: 0.88, blue: 0.98).opacity(0.18),
                                        Color.white.opacity(0.10)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1
                            )
                    )
            )
            .shadow(color: .black.opacity(0.45), radius: 32, y: 12)
    }
}

struct SetTimeSheetView: View {
    let initialElapsed: TimeInterval
    let onApply: (TimeInterval) -> Void
    let onCancel: () -> Void

    @State private var inputText: String
    @FocusState private var fieldFocused: Bool

    init(
        initialElapsed: TimeInterval,
        onApply: @escaping (TimeInterval) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.initialElapsed = initialElapsed
        self.onApply = onApply
        self.onCancel = onCancel
        self._inputText = State(initialValue: TimeFormatting.formatHMS(initialElapsed))
    }

    private var parsedSeconds: TimeInterval? {
        TimeParser.parse(inputText)
    }

    var body: some View {
        OceanModalCard(width: 400) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Label("Set Stopwatch Time", systemImage: "clock.arrow.2.circlepath")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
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

                VStack(alignment: .leading, spacing: 8) {
                    TextField("e.g. 00:25:00, 45m, 1h 15m, or 25", text: $inputText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 22, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.black.opacity(0.30))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(
                                            parsedSeconds != nil
                                                ? Color(red: 0.35, green: 0.90, blue: 0.98).opacity(0.55)
                                                : Color(red: 1.0, green: 0.45, blue: 0.45).opacity(0.7),
                                            lineWidth: 1.2
                                        )
                                )
                        )
                        .focused($fieldFocused)
                        .onSubmit {
                            if let parsed = parsedSeconds {
                                onApply(parsed)
                            }
                        }

                    HStack {
                        if let parsed = parsedSeconds {
                            Label(
                                "Will set to \(TimeFormatting.formatHMS(parsed))",
                                systemImage: "checkmark.circle.fill"
                            )
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(red: 0.42, green: 0.96, blue: 0.86))
                        } else {
                            Label(
                                "Enter HH:MM:SS, MM:SS, units (25m, 1h 20m), or minutes",
                                systemImage: "exclamationmark.triangle.fill"
                            )
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(red: 1.0, green: 0.56, blue: 0.52))
                        }
                        Spacer()
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("QUICK PRESETS")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(1.0)
                        .foregroundStyle(.white.opacity(0.55))

                    HStack(spacing: 8) {
                        presetChip("0:00", seconds: 0)
                        presetChip("25:00", seconds: 25 * 60)
                        presetChip("50:00", seconds: 50 * 60)
                        presetChip("1:00:00", seconds: 3600)
                        addChip("+5m", delta: 5 * 60)
                        addChip("+25m", delta: 25 * 60)
                    }
                }

                HStack(spacing: 10) {
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .buttonStyle(OceanSecondaryButtonStyle())

                    Button("Set Time") {
                        if let parsed = parsedSeconds {
                            onApply(parsed)
                        }
                    }
                    .disabled(parsedSeconds == nil)
                    .buttonStyle(OceanPrimaryButtonStyle())
                }
                .padding(.top, 4)
            }
            .padding(22)
        }
        .onAppear {
            fieldFocused = true
        }
    }

    private func presetChip(_ title: String, seconds: TimeInterval) -> some View {
        Button {
            inputText = TimeFormatting.formatHMS(seconds)
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.11), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func addChip(_ title: String, delta: TimeInterval) -> some View {
        Button {
            let base = parsedSeconds ?? initialElapsed
            inputText = TimeFormatting.formatHMS(base + delta)
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color(red: 0.45, green: 0.94, blue: 0.98))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color(red: 0.25, green: 0.85, blue: 0.95).opacity(0.16), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct OceanPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(Color(red: 0.02, green: 0.14, blue: 0.24))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.38, green: 0.94, blue: 0.96),
                                Color(red: 0.22, green: 0.80, blue: 0.98)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1.0) : 0.4)
            )
    }
}

struct OceanSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.88))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.18 : 0.10))
            )
    }
}
