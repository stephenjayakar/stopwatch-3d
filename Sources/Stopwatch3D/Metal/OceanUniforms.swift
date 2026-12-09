import simd

struct FrameUniforms {
    var viewProjectionMatrix: simd_float4x4
    var invViewProjectionMatrix: simd_float4x4
    /// xyz = camera world position, w = elapsed animation time (seconds)
    var cameraPosAndTime: SIMD4<Float>
    /// x = sailOffsetZ wrapped mod 256, y = runningFactor (0..1), z = waveAmpScale, w = rawSailDistance mod 2048
    var sailAndMotion: SIMD4<Float>
    /// xyz = normalized sun direction, w = pomodoroProgress (0..1)
    var sunDirAndPomodoro: SIMD4<Float>
    /// x = viewportWidth, y = viewportHeight, z = fogStart, w = fogEnd
    var viewportAndFog: SIMD4<Float>
}

struct OceanVertex {
    /// x = localX, y = localZ, z = u (0..1), w = v (0..1)
    var data: SIMD4<Float>
}

struct CloudInstance {
    /// xyz = base world position, w = uniform puff scale
    var posAndScale: SIMD4<Float>
    /// x = stretchX, y = stretchY, z = stretchZ, w = phase/driftSeed
    var stretchAndPhase: SIMD4<Float>
}

struct IslandVertex {
    var position: SIMD4<Float>
    var normal: SIMD4<Float>
    var color: SIMD4<Float>
}

struct IslandInstance {
    /// x = worldX, y = baseY, z = initialZOffset, w = scale
    var posAndScale: SIMD4<Float>
    /// x = yawRadians, y = tintWarmth, z = scrollSpeedMul, w = zSpanPeriod
    var rotationAndTint: SIMD4<Float>
}

struct RibbonVertex {
    /// xyz = local ribbon position, w = ribbonIndex
    var position: SIMD4<Float>
    /// x = u (0..1 along ribbon), y = v (0..1 across width), z = phase, w = ribbonLengthFactor
    var uvAndPhase: SIMD4<Float>
}

struct SprayInstance {
    /// x = baseX, y = baseZ, z = seed, w = scale
    var originAndSeed: SIMD4<Float>
    /// x = speed, y = arcHeight, z = lifeOffset, w = sideBias
    var params: SIMD4<Float>
}

extension simd_float4x4 {
    static func perspectiveMetal(
        fovYRadians: Float,
        aspect: Float,
        near: Float,
        far: Float
    ) -> simd_float4x4 {
        let safeAspect = max(aspect, 0.01)
        let yScale = 1.0 / tanf(fovYRadians * 0.5)
        let xScale = yScale / safeAspect
        let zScale = far / (near - far)

        return simd_float4x4(columns: (
            SIMD4<Float>(xScale, 0, 0, 0),
            SIMD4<Float>(0, yScale, 0, 0),
            SIMD4<Float>(0, 0, zScale, -1),
            SIMD4<Float>(0, 0, zScale * near, 0)
        ))
    }

    static func lookAt(
        eye: SIMD3<Float>,
        center: SIMD3<Float>,
        up: SIMD3<Float>
    ) -> simd_float4x4 {
        let f = simd_normalize(center - eye)
        let s = simd_normalize(simd_cross(f, up))
        let u = simd_cross(s, f)

        return simd_float4x4(columns: (
            SIMD4<Float>(s.x, u.x, -f.x, 0),
            SIMD4<Float>(s.y, u.y, -f.y, 0),
            SIMD4<Float>(s.z, u.z, -f.z, 0),
            SIMD4<Float>(-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1)
        ))
    }
}
