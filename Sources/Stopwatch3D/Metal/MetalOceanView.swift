import MetalKit
import SwiftUI

struct MetalOceanView: NSViewRepresentable {
    var isRunning: Bool
    var pomodoroProgress: Double

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView()
        let renderer = OceanRenderer()
        context.coordinator.renderer = renderer

        if let renderer {
            view.device = renderer.device
            view.delegate = renderer
            view.sampleCount = renderer.device.supportsTextureSampleCount(4) ? 4 : 1
            renderer.isRunning = isRunning
            renderer.pomodoroProgress = Float(pomodoroProgress)
        } else {
            view.device = MTLCreateSystemDefaultDevice()
        }

        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .depth32Float
        view.preferredFramesPerSecond = 60
        view.clearColor = MTLClearColor(red: 0.08, green: 0.48, blue: 0.88, alpha: 1.0)
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.autoresizingMask = [.width, .height]
        return view
    }

    func updateNSView(_ nsView: MTKView, context: Context) {
        context.coordinator.renderer?.isRunning = isRunning
        context.coordinator.renderer?.pomodoroProgress = Float(pomodoroProgress)
        if isRunning && nsView.preferredFramesPerSecond != 60 {
            nsView.preferredFramesPerSecond = 60
        }
    }

    @MainActor
    final class Coordinator {
        var renderer: OceanRenderer?
    }
}
