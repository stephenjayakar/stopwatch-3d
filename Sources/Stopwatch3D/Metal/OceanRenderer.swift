import AppKit
import CoreGraphics
import ImageIO
import Metal
import MetalKit
import simd
import Stopwatch3DCore
import UniformTypeIdentifiers

@MainActor
final class OceanRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    private let commandQueue: MTLCommandQueue

    private let skyPipeline: MTLRenderPipelineState
    private let cloudPipeline: MTLRenderPipelineState
    private let islandPipeline: MTLRenderPipelineState
    private let oceanPipeline: MTLRenderPipelineState
    private let ribbonPipeline: MTLRenderPipelineState
    private let sprayPipeline: MTLRenderPipelineState

    private let depthDisabledState: MTLDepthStencilState
    private let depthWriteState: MTLDepthStencilState
    private let depthReadOnlyState: MTLDepthStencilState

    private let oceanVertexBuffer: MTLBuffer
    private let oceanIndexBuffer: MTLBuffer
    private let oceanIndexCount: Int

    private let sphereVertexBuffer: MTLBuffer
    private let sphereIndexBuffer: MTLBuffer
    private let sphereIndexCount: Int
    private let cloudInstanceBuffer: MTLBuffer
    private let cloudInstanceCount: Int

    private let islandVertexBuffer: MTLBuffer
    private let islandIndexBuffer: MTLBuffer
    private let islandIndexCount: Int
    private let islandInstanceBuffer: MTLBuffer
    private let islandInstanceCount: Int

    private let ribbonVertexBuffer: MTLBuffer
    private let ribbonIndexBuffer: MTLBuffer
    private let ribbonIndexCount: Int

    private let sprayInstanceBuffer: MTLBuffer
    private let sprayInstanceCount: Int

    private let sampleCount: Int
    private let colorPixelFormat: MTLPixelFormat = .bgra8Unorm
    private let depthPixelFormat: MTLPixelFormat = .depth32Float

    // Live animation state
    private var lastFrameTimestamp: CFTimeInterval?
    private var animationTime: Float = 14.5
    private var sailDistance: Double = 62.0
    private var runningFactor: Float = 0

    var isRunning: Bool = false
    var pomodoroProgress: Float = 0

    init?(device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        guard let device, let commandQueue = device.makeCommandQueue() else {
            return nil
        }
        self.device = device
        self.commandQueue = commandQueue
        self.sampleCount = device.supportsTextureSampleCount(4) ? 4 : 1

        guard let library = Self.loadShaderLibrary(device: device) else {
            return nil
        }

        do {
            // Depth states
            let noDepthDesc = MTLDepthStencilDescriptor()
            noDepthDesc.depthCompareFunction = .always
            noDepthDesc.isDepthWriteEnabled = false
            guard let dDisabled = device.makeDepthStencilState(descriptor: noDepthDesc) else { return nil }
            self.depthDisabledState = dDisabled

            let writeDepthDesc = MTLDepthStencilDescriptor()
            writeDepthDesc.depthCompareFunction = .lessEqual
            writeDepthDesc.isDepthWriteEnabled = true
            guard let dWrite = device.makeDepthStencilState(descriptor: writeDepthDesc) else { return nil }
            self.depthWriteState = dWrite

            let readDepthDesc = MTLDepthStencilDescriptor()
            readDepthDesc.depthCompareFunction = .lessEqual
            readDepthDesc.isDepthWriteEnabled = false
            guard let dRead = device.makeDepthStencilState(descriptor: readDepthDesc) else { return nil }
            self.depthReadOnlyState = dRead

            // Pipelines
            self.skyPipeline = try Self.makePipeline(
                device: device,
                library: library,
                vertex: "skyVertex",
                fragment: "skyFragment",
                sampleCount: sampleCount,
                colorFormat: colorPixelFormat,
                depthFormat: depthPixelFormat,
                alphaBlend: false
            )
            self.cloudPipeline = try Self.makePipeline(
                device: device,
                library: library,
                vertex: "cloudVertex",
                fragment: "cloudFragment",
                sampleCount: sampleCount,
                colorFormat: colorPixelFormat,
                depthFormat: depthPixelFormat,
                alphaBlend: false
            )
            self.islandPipeline = try Self.makePipeline(
                device: device,
                library: library,
                vertex: "islandVertex",
                fragment: "islandFragment",
                sampleCount: sampleCount,
                colorFormat: colorPixelFormat,
                depthFormat: depthPixelFormat,
                alphaBlend: false
            )
            self.oceanPipeline = try Self.makePipeline(
                device: device,
                library: library,
                vertex: "oceanVertex",
                fragment: "oceanFragment",
                sampleCount: sampleCount,
                colorFormat: colorPixelFormat,
                depthFormat: depthPixelFormat,
                alphaBlend: false
            )
            self.ribbonPipeline = try Self.makePipeline(
                device: device,
                library: library,
                vertex: "ribbonVertex",
                fragment: "ribbonFragment",
                sampleCount: sampleCount,
                colorFormat: colorPixelFormat,
                depthFormat: depthPixelFormat,
                alphaBlend: true
            )
            self.sprayPipeline = try Self.makePipeline(
                device: device,
                library: library,
                vertex: "sprayVertex",
                fragment: "sprayFragment",
                sampleCount: sampleCount,
                colorFormat: colorPixelFormat,
                depthFormat: depthPixelFormat,
                alphaBlend: true
            )
        } catch {
            return nil
        }

        // Meshes & Buffers
        let ocean = OceanMeshBuilder.buildOceanGrid()
        guard let ovb = Self.makeBuffer(device: device, array: ocean.vertices),
              let oib = Self.makeBuffer(device: device, array: ocean.indices) else {
            return nil
        }
        self.oceanVertexBuffer = ovb
        self.oceanIndexBuffer = oib
        self.oceanIndexCount = ocean.indices.count

        let sphere = OceanMeshBuilder.buildIcosphere(subdivisions: 2)
        let clouds = OceanMeshBuilder.buildCloudInstances()
        guard let svb = Self.makeBuffer(device: device, array: sphere.vertices),
              let sib = Self.makeBuffer(device: device, array: sphere.indices),
              let cib = Self.makeBuffer(device: device, array: clouds) else {
            return nil
        }
        self.sphereVertexBuffer = svb
        self.sphereIndexBuffer = sib
        self.sphereIndexCount = sphere.indices.count
        self.cloudInstanceBuffer = cib
        self.cloudInstanceCount = clouds.count

        let islandMesh = OceanMeshBuilder.buildIslandMesh()
        let islandInstances = OceanMeshBuilder.buildIslandInstances()
        guard let ivb = Self.makeBuffer(device: device, array: islandMesh.vertices),
              let iib = Self.makeBuffer(device: device, array: islandMesh.indices),
              let isInstBuf = Self.makeBuffer(device: device, array: islandInstances) else {
            return nil
        }
        self.islandVertexBuffer = ivb
        self.islandIndexBuffer = iib
        self.islandIndexCount = islandMesh.indices.count
        self.islandInstanceBuffer = isInstBuf
        self.islandInstanceCount = islandInstances.count

        let ribbons = OceanMeshBuilder.buildWindRibbons()
        guard let rvb = Self.makeBuffer(device: device, array: ribbons.vertices),
              let rib = Self.makeBuffer(device: device, array: ribbons.indices) else {
            return nil
        }
        self.ribbonVertexBuffer = rvb
        self.ribbonIndexBuffer = rib
        self.ribbonIndexCount = ribbons.indices.count

        let spray = OceanMeshBuilder.buildSprayInstances()
        guard let spBuf = Self.makeBuffer(device: device, array: spray) else {
            return nil
        }
        self.sprayInstanceBuffer = spBuf
        self.sprayInstanceCount = spray.count

        super.init()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let rawDelta = lastFrameTimestamp.map { now - $0 } ?? (1.0 / 60.0)
        lastFrameTimestamp = now
        let dt = Float(min(max(rawDelta, 1.0 / 240.0), 0.05))

        let targetRun: Float = isRunning ? 1.0 : 0.0
        runningFactor += (targetRun - runningFactor) * min(1.0, dt * 6.5)
        if runningFactor < 0.002 && !isRunning {
            runningFactor = 0.0
        } else if runningFactor > 0.998 && isRunning {
            runningFactor = 1.0
        }

        if isRunning {
            animationTime += dt * 1.35
            sailDistance += 14.5 * Double(dt)
        }

        let targetFPS = (isRunning || runningFactor > 0.002) ? 60 : 15
        if view.preferredFramesPerSecond != targetFPS {
            view.preferredFramesPerSecond = targetFPS
        }

        guard let renderPassDescriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor) else {
            return
        }

        let width = Float(max(view.drawableSize.width, 1))
        let height = Float(max(view.drawableSize.height, 1))
        let uniforms = makeUniforms(
            width: width,
            height: height,
            time: animationTime,
            sailDistance: sailDistance,
            runningFactor: runningFactor,
            pomodoroProgress: pomodoroProgress
        )

        encodeScene(encoder: encoder, uniforms: uniforms)
        encoder.endEncoding()

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    func renderOffscreenImage(
        width: Int,
        height: Int,
        time: Float = 14.5,
        sailDistance: Double = 62.0,
        runningFactor: Float = 1.0,
        pomodoroProgress: Float = 0.72
    ) -> CGImage? {
        let colorDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: colorPixelFormat,
            width: width,
            height: height,
            mipmapped: false
        )
        colorDesc.usage = [.renderTarget, .shaderRead]
        colorDesc.storageMode = .shared
        guard let resolveTexture = device.makeTexture(descriptor: colorDesc) else {
            return nil
        }

        let msaaTexture: MTLTexture?
        if sampleCount > 1 {
            let msaaDesc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: colorPixelFormat,
                width: width,
                height: height,
                mipmapped: false
            )
            msaaDesc.textureType = .type2DMultisample
            msaaDesc.sampleCount = sampleCount
            msaaDesc.usage = .renderTarget
            msaaDesc.storageMode = .private
            msaaTexture = device.makeTexture(descriptor: msaaDesc)
        } else {
            msaaTexture = nil
        }

        let depthDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: depthPixelFormat,
            width: width,
            height: height,
            mipmapped: false
        )
        depthDesc.textureType = sampleCount > 1 ? .type2DMultisample : .type2D
        depthDesc.sampleCount = sampleCount
        depthDesc.usage = .renderTarget
        depthDesc.storageMode = .private
        guard let depthTexture = device.makeTexture(descriptor: depthDesc) else {
            return nil
        }

        let pass = MTLRenderPassDescriptor()
        if let msaaTexture {
            pass.colorAttachments[0].texture = msaaTexture
            pass.colorAttachments[0].resolveTexture = resolveTexture
            pass.colorAttachments[0].storeAction = .multisampleResolve
        } else {
            pass.colorAttachments[0].texture = resolveTexture
            pass.colorAttachments[0].storeAction = .store
        }
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0.1, green: 0.45, blue: 0.85, alpha: 1.0)

        pass.depthAttachment.texture = depthTexture
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1.0

        guard let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
            return nil
        }

        let uniforms = makeUniforms(
            width: Float(width),
            height: Float(height),
            time: time,
            sailDistance: sailDistance,
            runningFactor: runningFactor,
            pomodoroProgress: pomodoroProgress
        )

        encodeScene(encoder: encoder, uniforms: uniforms)
        encoder.endEncoding()

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        let bytesPerRow = width * 4
        var pixelBytes = [UInt8](repeating: 0, count: bytesPerRow * height)
        resolveTexture.getBytes(
            &pixelBytes,
            bytesPerRow: bytesPerRow,
            from: MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0
        )

        // BGRA8Unorm -> CGImage with premultipliedFirst + byteOrder32Little
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let provider = CGDataProvider(data: Data(pixelBytes) as CFData) else {
            return nil
        }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    static func writePNG(_ image: CGImage, to url: URL) -> Bool {
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        guard let dest = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            return false
        }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest)
    }

    private func makeUniforms(
        width: Float,
        height: Float,
        time: Float,
        sailDistance: Double,
        runningFactor: Float,
        pomodoroProgress: Float
    ) -> FrameUniforms {
        let aspect = width / max(height, 1.0)
        let bobY = sinf(time * 1.45) * 0.22
        let roll = sinf(time * 0.92) * 0.014

        let eye = SIMD3<Float>(0.0, 4.15 + bobY, 7.6)
        let center = SIMD3<Float>(0.0, 1.25 + bobY * 0.35, -24.0)
        let up = SIMD3<Float>(sinf(roll), cosf(roll), 0.0)

        let view = simd_float4x4.lookAt(eye: eye, center: center, up: up)
        let proj = simd_float4x4.perspectiveMetal(
            fovYRadians: 54.0 * (.pi / 180.0),
            aspect: aspect,
            near: 0.4,
            far: 450.0
        )
        let viewProj = proj * view
        let invViewProj = simd_inverse(viewProj)

        let sunDir = simd_normalize(SIMD3<Float>(0.42, 0.34, -0.84))
        let wrappedSail = Float(sailDistance.truncatingRemainder(dividingBy: 256.0))
        let rawSailMod = Float(sailDistance.truncatingRemainder(dividingBy: 2048.0))
        let waveAmpScale: Float = 1.05

        return FrameUniforms(
            viewProjectionMatrix: viewProj,
            invViewProjectionMatrix: invViewProj,
            cameraPosAndTime: SIMD4<Float>(eye.x, eye.y, eye.z, time),
            sailAndMotion: SIMD4<Float>(wrappedSail, runningFactor, waveAmpScale, rawSailMod),
            sunDirAndPomodoro: SIMD4<Float>(sunDir.x, sunDir.y, sunDir.z, pomodoroProgress),
            viewportAndFog: SIMD4<Float>(width, height, 72.0, 168.0)
        )
    }

    private func encodeScene(encoder: MTLRenderCommandEncoder, uniforms: FrameUniforms) {
        var frame = uniforms

        // 1. Sky Dome
        encoder.setRenderPipelineState(skyPipeline)
        encoder.setDepthStencilState(depthDisabledState)
        encoder.setCullMode(.none)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        // 2. Cel-shaded 3D Cumulus Clouds
        encoder.setRenderPipelineState(cloudPipeline)
        encoder.setDepthStencilState(depthWriteState)
        encoder.setCullMode(.back)
        encoder.setVertexBuffer(sphereVertexBuffer, offset: 0, index: 0)
        encoder.setVertexBuffer(cloudInstanceBuffer, offset: 0, index: 1)
        encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        encoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: sphereIndexCount,
            indexType: .uint16,
            indexBuffer: sphereIndexBuffer,
            indexBufferOffset: 0,
            instanceCount: cloudInstanceCount
        )

        // 3. Distant Great Sea Islands
        encoder.setRenderPipelineState(islandPipeline)
        encoder.setDepthStencilState(depthWriteState)
        encoder.setCullMode(.back)
        encoder.setVertexBuffer(islandVertexBuffer, offset: 0, index: 0)
        encoder.setVertexBuffer(islandInstanceBuffer, offset: 0, index: 1)
        encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        encoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: islandIndexCount,
            indexType: .uint32,
            indexBuffer: islandIndexBuffer,
            indexBufferOffset: 0,
            instanceCount: islandInstanceCount
        )

        // 4. Wind Waker 3D Gerstner Ocean (disable culling so steep waves never drop faces)
        encoder.setRenderPipelineState(oceanPipeline)
        encoder.setDepthStencilState(depthWriteState)
        encoder.setCullMode(.none)
        encoder.setVertexBuffer(oceanVertexBuffer, offset: 0, index: 0)
        encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        encoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: oceanIndexCount,
            indexType: .uint32,
            indexBuffer: oceanIndexBuffer,
            indexBufferOffset: 0
        )

        // 5a. Curled Wind Waker Wind Ribbons
        encoder.setRenderPipelineState(ribbonPipeline)
        encoder.setDepthStencilState(depthReadOnlyState)
        encoder.setCullMode(.none)
        encoder.setVertexBuffer(ribbonVertexBuffer, offset: 0, index: 0)
        encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        encoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: ribbonIndexCount,
            indexType: .uint32,
            indexBuffer: ribbonIndexBuffer,
            indexBufferOffset: 0
        )

        // 5b. Sea Spray Particles
        encoder.setRenderPipelineState(sprayPipeline)
        encoder.setDepthStencilState(depthReadOnlyState)
        encoder.setCullMode(.none)
        encoder.setVertexBuffer(sprayInstanceBuffer, offset: 0, index: 0)
        encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        encoder.drawPrimitives(
            type: .triangle,
            vertexStart: 0,
            vertexCount: 6,
            instanceCount: sprayInstanceCount
        )
    }

    private static func makeBuffer<T>(device: MTLDevice, array: [T]) -> MTLBuffer? {
        guard !array.isEmpty else { return nil }
        return array.withUnsafeBytes { ptr in
            guard let base = ptr.baseAddress else { return nil }
            return device.makeBuffer(bytes: base, length: ptr.count, options: .storageModeShared)
        }
    }

    private static func makePipeline(
        device: MTLDevice,
        library: MTLLibrary,
        vertex: String,
        fragment: String,
        sampleCount: Int,
        colorFormat: MTLPixelFormat,
        depthFormat: MTLPixelFormat,
        alphaBlend: Bool
    ) throws -> MTLRenderPipelineState {
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: vertex)
        desc.fragmentFunction = library.makeFunction(name: fragment)
        desc.rasterSampleCount = sampleCount
        desc.depthAttachmentPixelFormat = depthFormat
        desc.colorAttachments[0].pixelFormat = colorFormat

        if alphaBlend {
            desc.colorAttachments[0].isBlendingEnabled = true
            desc.colorAttachments[0].rgbBlendOperation = .add
            desc.colorAttachments[0].alphaBlendOperation = .add
            desc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
            desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            desc.colorAttachments[0].sourceAlphaBlendFactor = .one
            desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }

        return try device.makeRenderPipelineState(descriptor: desc)
    }

    private static func loadShaderLibrary(device: MTLDevice) -> MTLLibrary? {
        if let mainLibURL = Bundle.main.url(forResource: "default", withExtension: "metallib"),
           let lib = try? device.makeLibrary(URL: mainLibURL) {
            return lib
        }
        if let defaultLib = device.makeDefaultLibrary() {
            return defaultLib
        }
        if let sourceURL = Bundle.module.url(forResource: "OceanShaders", withExtension: "metal"),
           let source = try? String(contentsOf: sourceURL, encoding: .utf8),
           let lib = try? device.makeLibrary(source: source, options: nil) {
            return lib
        }
        return nil
    }
}
