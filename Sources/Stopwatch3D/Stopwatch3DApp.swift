import AppKit
import CoreGraphics
import Stopwatch3DCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            for window in NSApp.windows {
                Self.configureWindow(window)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        model?.prepareForTermination()
    }

    static func configureWindow(_ window: NSWindow) {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 640, height: 480)
        window.backgroundColor = NSColor(red: 0.04, green: 0.25, blue: 0.56, alpha: 1.0)
    }
}

@main
struct Stopwatch3DApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model: AppModel

    init() {
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--render-preview"), idx + 1 < args.count {
            let outputPath = args[idx + 1]
            let exitCode = HeadlessExporter.renderOceanPreview(to: URL(fileURLWithPath: outputPath))
            exit(exitCode)
        }
        if let idx = args.firstIndex(of: "--capture-screenshots"), idx + 1 < args.count {
            let outputDir = args[idx + 1]
            let exitCode = MainActor.assumeIsolated {
                HeadlessExporter.captureFullAppScreenshots(to: URL(fileURLWithPath: outputDir))
            }
            exit(exitCode)
        }

        self._model = State(initialValue: AppModel())
    }

    var body: some Scene {
        WindowGroup("Stopwatch 3D") {
            ContentView(model: model)
                .frame(minWidth: 640, minHeight: 480)
                .onAppear {
                    appDelegate.model = model
                    if let window = NSApp.windows.first {
                        AppDelegate.configureWindow(window)
                    }
                }
        }
        .defaultSize(width: 980, height: 640)
        .commands {
            CommandMenu("Timer") {
                Button(model.isRunning ? "Pause" : "Start") {
                    model.toggleStartStop()
                }
                Button("Set Time...") {
                    model.openSetTime()
                }
                Button("Reset Timer") {
                    model.requestReset()
                }
                Divider()
                Button("Daily Records...") {
                    model.openRecords()
                }
                .keyboardShortcut("l", modifiers: .command)
            }
        }
    }
}

private enum HeadlessExporter {
    static func renderOceanPreview(to url: URL) -> Int32 {
        let code = MainActor.assumeIsolated { () -> Int32 in
            guard let renderer = OceanRenderer(),
                  let image = renderer.renderOffscreenImage(
                    width: 1440,
                    height: 900,
                    time: 14.5,
                    sailDistance: 62.0,
                    runningFactor: 1.0,
                    pomodoroProgress: 0.72
                  ),
                  OceanRenderer.writePNG(image, to: url) else {
                fputs("Failed to render Metal ocean preview\n", stderr)
                return 1
            }
            return 0
        }
        return code
    }

    @MainActor
    static func captureFullAppScreenshots(to directoryURL: URL) -> Int32 {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)

        guard let renderer = OceanRenderer() else {
            fputs("Failed to initialize Metal OceanRenderer\n", stderr)
            return 1
        }

        struct ShotSpec {
            let filename: String
            let time: Float
            let sailDistance: Double
            let runningFactor: Float
            let model: AppModel
        }

        let runningModel = AppModel.makeDemoModel(
            elapsed: 1122.6, // 00:18:42.6 (~75% Pomodoro)
            isRunning: true,
            populateRecords: true,
            includeYesterday: true
        )

        let pausedModel = AppModel.makeDemoModel(
            elapsed: 1122.6, // 00:18:42.6 (still & greyed out when paused)
            isRunning: false,
            populateRecords: true,
            includeYesterday: true
        )

        let multiPomodoroModel = AppModel.makeDemoModel(
            elapsed: 3255.2, // 00:54:15.2 (2 completed Pomodoros)
            isRunning: true,
            populateRecords: true,
            includeYesterday: true
        )

        let resetModel = AppModel.makeDemoModel(
            elapsed: 6138.0, // 01:42:18
            isRunning: false,
            populateRecords: true,
            includeYesterday: false
        )
        resetModel.requestReset()

        let recordsModel = AppModel.makeDemoModel(
            elapsed: 2740.4,
            isRunning: false,
            populateRecords: true,
            includeYesterday: true,
            modal: .records
        )

        let specs: [ShotSpec] = [
            ShotSpec(filename: "01-running.png", time: 14.5, sailDistance: 62.0, runningFactor: 1.0, model: runningModel),
            ShotSpec(filename: "02-paused-still.png", time: 14.5, sailDistance: 62.0, runningFactor: 0.0, model: pausedModel),
            ShotSpec(filename: "02-pomodoro-multi.png", time: 23.0, sailDistance: 128.0, runningFactor: 1.0, model: multiPomodoroModel),
            ShotSpec(filename: "03-reset-assign.png", time: 18.2, sailDistance: 88.0, runningFactor: 0.0, model: resetModel),
            ShotSpec(filename: "04-records-editor.png", time: 20.5, sailDistance: 102.0, runningFactor: 0.0, model: recordsModel)
        ]

        let logicalSize = CGSize(width: 980, height: 640)
        let scale: CGFloat = 2.0

        for spec in specs {
            let pomoProgress = Float(spec.model.pomodoroState.progress)
            guard let bgImage = renderer.renderOffscreenImage(
                width: Int(logicalSize.width * scale),
                height: Int(logicalSize.height * scale),
                time: spec.time,
                sailDistance: spec.sailDistance,
                runningFactor: spec.runningFactor,
                pomodoroProgress: pomoProgress
            ) else {
                fputs("Failed to render background for \(spec.filename)\n", stderr)
                return 1
            }

            let view = ContentView(model: spec.model, previewBackgroundImage: bgImage)
                .frame(width: logicalSize.width, height: logicalSize.height)
            let imageRenderer = ImageRenderer(content: view)
            imageRenderer.scale = scale

            guard let finalImage = imageRenderer.cgImage else {
                fputs("Failed to rasterize SwiftUI view for \(spec.filename)\n", stderr)
                return 1
            }

            let outURL = directoryURL.appendingPathComponent(spec.filename)
            guard OceanRenderer.writePNG(finalImage, to: outURL) else {
                fputs("Failed to write \(outURL.path)\n", stderr)
                return 1
            }
        }

        return 0
    }
}
