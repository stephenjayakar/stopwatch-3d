import AppKit
import CoreGraphics
import Stopwatch3DCore
import SwiftUI

struct ContentView: View {
    let model: AppModel
    var previewBackgroundImage: CGImage? = nil

    @State private var monitorHolder = KeyboardMonitorHolder()

    var body: some View {
        ZStack {
            backgroundLayer
                .ignoresSafeArea()

            // Subtle readability scrim centered behind the stopwatch digits.
            RadialGradient(
                colors: [
                    Color(red: 0.02, green: 0.11, blue: 0.25).opacity(0.42),
                    Color(red: 0.02, green: 0.11, blue: 0.25).opacity(0.14),
                    .clear
                ],
                center: .center,
                startRadius: 30,
                endRadius: 360
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                topBar
                    .padding(.leading, 82)
                    .padding(.trailing, 20)
                    .padding(.top, 14)

                if let toast = model.toast {
                    toastBanner(toast)
                        .padding(.top, 12)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                Spacer()

                centerStopwatchHUD

                Spacer()

                PomodoroBarView(
                    state: model.pomodoroState,
                    isRunning: model.isRunning,
                    soundEnabled: model.pomodoroSoundEnabled,
                    flashToken: model.pomodoroFlashToken,
                    onToggleSound: { model.togglePomodoroSound() }
                )
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }

            if let modal = model.activeModal {
                modalOverlay(modal)
                    .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.26, dampingFraction: 0.88), value: model.activeModal != nil)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: model.toast?.id)
        .onAppear {
            if previewBackgroundImage == nil {
                monitorHolder.install(model: model)
            }
        }
        .onDisappear {
            monitorHolder.uninstall()
        }
    }

    @ViewBuilder
    private var backgroundLayer: some View {
        if let cgImage = previewBackgroundImage {
            Image(decorative: cgImage, scale: 1.0)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            MetalOceanView(
                isRunning: model.isRunning,
                pomodoroProgress: model.pomodoroState.progress
            )
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                Text(model.todayKey.displayTitle(relativeTo: model.todayKey))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))

                Circle()
                    .fill(.white.opacity(0.35))
                    .frame(width: 3, height: 3)

                HStack(spacing: 5) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(red: 1.0, green: 0.85, blue: 0.36))
                    Text("Best \(TimeFormatting.formatHMS(model.todayBestDuration))")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .background(glassPillBackground)

            Spacer()

            HStack(spacing: 8) {
                topActionButton(title: "Set", key: "S", icon: "clock.arrow.2.circlepath") {
                    model.openSetTime()
                }
                topActionButton(title: "Reset", key: "R", icon: "arrow.counterclockwise") {
                    model.requestReset()
                }
                topActionButton(title: "Records", key: "E", icon: "chart.bar.doc.horizontal") {
                    model.openRecords()
                }
            }
        }
    }

    private func topActionButton(
        title: String,
        key: String,
        icon: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(red: 0.45, green: 0.94, blue: 0.98))
                Text(title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.95))
                Text(key)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 4))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(glassPillBackground)
        }
        .buttonStyle(.plain)
    }

    private var glassPillBackground: some View {
        Capsule()
            .fill(Color(red: 0.03, green: 0.11, blue: 0.23).opacity(0.64))
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.9)
            )
            .shadow(color: .black.opacity(0.20), radius: 10, y: 4)
    }

    private func toastBanner(_ toast: AppModel.ToastState) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(Color(red: 0.42, green: 0.96, blue: 0.86))

            Text(toast.message)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)

            if toast.undoToken != nil {
                Button("Undo") {
                    model.undoLastReset()
                }
                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                .foregroundStyle(Color(red: 0.02, green: 0.14, blue: 0.24))
                .padding(.horizontal, 10)
                .padding(.vertical, 3.5)
                .background(Color(red: 0.40, green: 0.94, blue: 0.96), in: Capsule())
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 8)
        .background(glassPillBackground)
    }

    private var centerStopwatchHUD: some View {
        VStack(spacing: 14) {
            statusBadge

            Button {
                model.toggleStartStop()
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(TimeFormatting.formatHMS(model.displayedElapsed))
                        .font(.system(size: 86, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text(TimeFormatting.formatTenths(model.displayedElapsed))
                        .font(.system(size: 36, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.76))
                }
                .shadow(color: Color(red: 0.01, green: 0.08, blue: 0.22).opacity(0.65), radius: 18, y: 6)
                .shadow(color: .black.opacity(0.32), radius: 3, y: 2)
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                shortcutHint(key: "Space", label: model.isRunning ? "Pause" : "Start") {
                    model.toggleStartStop()
                }
                shortcutHint(key: "S", label: "Set") {
                    model.openSetTime()
                }
                shortcutHint(key: "R", label: "Reset") {
                    model.requestReset()
                }
                shortcutHint(key: "E", label: "Records") {
                    model.openRecords()
                }
            }
            .padding(.top, 2)
        }
    }

    private var statusBadge: some View {
        let dotColor: Color
        let label: String
        if model.isRunning {
            dotColor = Color(red: 0.34, green: 0.96, blue: 0.80)
            label = "SAILING"
        } else if model.displayedElapsed > 0.001 {
            dotColor = Color(red: 1.0, green: 0.84, blue: 0.36)
            label = "PAUSED"
        } else {
            dotColor = Color.white.opacity(0.70)
            label = "READY"
        }

        return HStack(spacing: 7) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
                .shadow(color: dotColor.opacity(0.85), radius: 5)
            Text(label)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(1.6)
                .foregroundStyle(.white.opacity(0.95))
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 5)
        .background(glassPillBackground)
    }

    private func shortcutHint(key: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(key)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 5))
                Text(label)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.84))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(Color(red: 0.03, green: 0.11, blue: 0.23).opacity(0.45))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75))
            )
        }
        .buttonStyle(.plain)
    }

    private func modalOverlay(_ modal: AppModel.ActiveModal) -> some View {
        ZStack {
            Color.black.opacity(0.38)
                .ignoresSafeArea()
                .onTapGesture {
                    model.dismissModal()
                }

            switch modal {
            case .setTime:
                SetTimeSheetView(
                    initialElapsed: model.displayedElapsed,
                    onApply: { model.applySetTime($0) },
                    onCancel: { model.dismissModal() }
                )
            case let .resetAssign(context):
                ResetAssignSheetView(
                    context: context,
                    onChoose: { model.confirmResetAssignment($0) },
                    onCancel: { model.dismissModal() }
                )
            case .records:
                RecordEditorSheetView(
                    model: model,
                    isSnapshotRendering: previewBackgroundImage != nil,
                    onClose: { model.dismissModal() }
                )
            }
        }
    }
}

@MainActor
private final class KeyboardMonitorHolder {
    private var monitor: Any?

    func install(model: AppModel) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak model] event in
            let keyCode = event.keyCode
            let modifierFlags = event.modifierFlags
            let characters = event.charactersIgnoringModifiers
            let consumed = MainActor.assumeIsolated {
                guard let model else { return false }
                return Self.handleKeyDown(
                    keyCode: keyCode,
                    modifierFlags: modifierFlags,
                    charactersIgnoringModifiers: characters,
                    model: model
                )
            }
            return consumed ? nil : event
        }
    }

    func uninstall() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    private static func handleKeyDown(
        keyCode: UInt16,
        modifierFlags: NSEvent.ModifierFlags,
        charactersIgnoringModifiers: String?,
        model: AppModel
    ) -> Bool {
        let disallowed: NSEvent.ModifierFlags = [.command, .control, .option]
        if !modifierFlags.intersection(disallowed).isEmpty {
            return false
        }

        if let responder = NSApp.keyWindow?.firstResponder, responder is NSTextView {
            if keyCode == 53, model.activeModal != nil {
                model.dismissModal()
                return true
            }
            return false
        }

        if let modal = model.activeModal {
            if keyCode == 53 {
                model.dismissModal()
                return true
            }
            if case let .resetAssign(ctx) = modal {
                if keyCode == 36 || keyCode == 76 {
                    model.confirmResetAssignment(ctx.recommendedTarget)
                    return true
                }
                switch charactersIgnoringModifiers?.lowercased() {
                case "y":
                    model.confirmResetAssignment(.yesterday)
                    return true
                case "t":
                    model.confirmResetAssignment(.today)
                    return true
                case "d":
                    model.confirmResetAssignment(.discard)
                    return true
                default:
                    break
                }
            }
            return false
        }

        if keyCode == 49 {
            model.toggleStartStop()
            return true
        }

        switch charactersIgnoringModifiers?.lowercased() {
        case "r":
            model.requestReset()
            return true
        case "s":
            model.openSetTime()
            return true
        case "e":
            model.openRecords()
            return true
        default:
            return false
        }
    }
}
