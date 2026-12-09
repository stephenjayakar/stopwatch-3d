import Foundation
import simd

enum OceanMeshBuilder {
    static func buildOceanGrid(cols: Int = 220, rows: Int = 220) -> (vertices: [OceanVertex], indices: [UInt32]) {
        var vertices: [OceanVertex] = []
        vertices.reserveCapacity(cols * rows)

        for row in 0..<rows {
            let v = Float(row) / Float(rows - 1)
            let t = powf(v, 1.85)
            let z = 11.0 + (-172.0 - 11.0) * t
            let halfWidth = 34.0 + (210.0 - 34.0) * t

            for col in 0..<cols {
                let u = Float(col) / Float(cols - 1)
                let x = (u * 2.0 - 1.0) * halfWidth
                vertices.append(OceanVertex(data: SIMD4<Float>(x, z, u, v)))
            }
        }

        var indices: [UInt32] = []
        indices.reserveCapacity((cols - 1) * (rows - 1) * 6)
        for row in 0..<(rows - 1) {
            for col in 0..<(cols - 1) {
                let i0 = UInt32(row * cols + col)
                let i1 = i0 + 1
                let i2 = UInt32((row + 1) * cols + col)
                let i3 = i2 + 1
                indices.append(i0)
                indices.append(i2)
                indices.append(i1)
                indices.append(i1)
                indices.append(i2)
                indices.append(i3)
            }
        }

        return (vertices, indices)
    }

    static func buildIcosphere(subdivisions: Int = 2) -> (vertices: [SIMD4<Float>], indices: [UInt16]) {
        let phi: Float = (1.0 + sqrtf(5.0)) * 0.5
        var positions: [SIMD3<Float>] = [
            SIMD3(-1, phi, 0), SIMD3(1, phi, 0), SIMD3(-1, -phi, 0), SIMD3(1, -phi, 0),
            SIMD3(0, -1, phi), SIMD3(0, 1, phi), SIMD3(0, -1, -phi), SIMD3(0, 1, -phi),
            SIMD3(phi, 0, -1), SIMD3(phi, 0, 1), SIMD3(-phi, 0, -1), SIMD3(-phi, 0, 1)
        ].map { simd_normalize($0) }

        var faces: [(UInt16, UInt16, UInt16)] = [
            (0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11),
            (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
            (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9),
            (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)
        ]

        for _ in 0..<subdivisions {
            var midpointCache: [UInt32: UInt16] = [:]
            var nextFaces: [(UInt16, UInt16, UInt16)] = []
            nextFaces.reserveCapacity(faces.count * 4)

            func midpoint(_ a: UInt16, _ b: UInt16) -> UInt16 {
                let lo = min(a, b)
                let hi = max(a, b)
                let key = (UInt32(lo) << 16) | UInt32(hi)
                if let cached = midpointCache[key] {
                    return cached
                }
                let p = simd_normalize((positions[Int(a)] + positions[Int(b)]) * 0.5)
                let idx = UInt16(positions.count)
                positions.append(p)
                midpointCache[key] = idx
                return idx
            }

            for (a, b, c) in faces {
                let ab = midpoint(a, b)
                let bc = midpoint(b, c)
                let ca = midpoint(c, a)
                nextFaces.append((a, ab, ca))
                nextFaces.append((b, bc, ab))
                nextFaces.append((c, ca, bc))
                nextFaces.append((ab, bc, ca))
            }
            faces = nextFaces
        }

        let verts = positions.map { SIMD4<Float>($0.x, $0.y, $0.z, 1.0) }
        var indices: [UInt16] = []
        indices.reserveCapacity(faces.count * 3)
        for (a, b, c) in faces {
            indices.append(a)
            indices.append(b)
            indices.append(c)
        }
        return (verts, indices)
    }

    static func buildCloudInstances() -> [CloudInstance] {
        struct ClusterSpec {
            let center: SIMD3<Float>
            let scale: Float
            let seed: Float
        }

        let clusters: [ClusterSpec] = [
            ClusterSpec(center: SIMD3(-115, 27, -142), scale: 1.35, seed: 0.4),
            ClusterSpec(center: SIMD3(-76, 22, -122), scale: 1.05, seed: 1.1),
            ClusterSpec(center: SIMD3(-42, 29, -148), scale: 1.25, seed: 1.9),
            ClusterSpec(center: SIMD3(4, 27, -154), scale: 1.10, seed: 2.7),
            ClusterSpec(center: SIMD3(54, 26, -134), scale: 1.25, seed: 3.4),
            ClusterSpec(center: SIMD3(114, 24, -142), scale: 1.20, seed: 4.2),
            ClusterSpec(center: SIMD3(-94, 19, -90), scale: 0.85, seed: 5.0),
            ClusterSpec(center: SIMD3(-54, 25, -88), scale: 0.80, seed: 5.8),
            ClusterSpec(center: SIMD3(32, 22, -96), scale: 0.85, seed: 6.5),
            ClusterSpec(center: SIMD3(96, 23, -92), scale: 0.90, seed: 7.3),
            ClusterSpec(center: SIMD3(-130, 21, -104), scale: 1.05, seed: 8.1),
            ClusterSpec(center: SIMD3(136, 19, -108), scale: 1.05, seed: 8.9),
            ClusterSpec(center: SIMD3(-18, 22, -112), scale: 0.78, seed: 9.6),
            ClusterSpec(center: SIMD3(86, 33, -158), scale: 1.25, seed: 10.4)
        ]

        // Each cumulus cluster has a flat-bottomed billowing Wind Waker puff silhouette.
        let puffOffsets: [(SIMD3<Float>, SIMD3<Float>, Float)] = [
            (SIMD3(0.0, 0.8, 0.0), SIMD3(1.55, 1.05, 1.10), 4.6),
            (SIMD3(-4.2, 0.2, 0.4), SIMD3(1.35, 0.92, 1.00), 3.6),
            (SIMD3(4.3, 0.3, -0.3), SIMD3(1.40, 0.94, 1.02), 3.7),
            (SIMD3(-1.8, 2.5, -0.2), SIMD3(1.12, 1.08, 0.95), 3.3),
            (SIMD3(2.1, 2.2, 0.2), SIMD3(1.08, 1.02, 0.96), 3.1),
            (SIMD3(-7.4, -0.3, 0.6), SIMD3(1.20, 0.78, 0.92), 2.5),
            (SIMD3(7.6, -0.2, -0.4), SIMD3(1.22, 0.80, 0.94), 2.6)
        ]

        var result: [CloudInstance] = []
        result.reserveCapacity(clusters.count * puffOffsets.count)

        for cluster in clusters {
            for (idx, (offset, stretch, baseScale)) in puffOffsets.enumerated() {
                let jitter = sinf(cluster.seed * 2.3 + Float(idx) * 1.7) * 0.14
                let pos = cluster.center + offset * cluster.scale
                let scale = baseScale * cluster.scale * (1.0 + jitter)
                result.append(
                    CloudInstance(
                        posAndScale: SIMD4<Float>(pos.x, pos.y, pos.z, scale),
                        stretchAndPhase: SIMD4<Float>(stretch.x, stretch.y, stretch.z, cluster.seed + Float(idx) * 0.25)
                    )
                )
            }
        }
        return result
    }

    static func buildIslandMesh() -> (vertices: [IslandVertex], indices: [UInt32]) {
        // Stylized Wind Waker Great Sea stepped rocky spire + lush green plateau + sandy shoreline.
        let rings: [(y: Float, radius: Float, irregularity: Float, color: SIMD3<Float>)] = [
            (-1.2, 11.2, 0.14, SIMD3(0.86, 0.78, 0.56)), // Submerged sand base
            (0.25, 9.8, 0.16, SIMD3(0.92, 0.83, 0.58)),  // Warm beach ring
            (1.15, 7.6, 0.18, SIMD3(0.46, 0.42, 0.38)),  // Lower cliff
            (3.40, 6.4, 0.22, SIMD3(0.50, 0.46, 0.40)),  // Steep rocky wall
            (4.10, 5.4, 0.18, SIMD3(0.25, 0.66, 0.30)),  // Lush grassy terrace
            (5.50, 3.6, 0.16, SIMD3(0.22, 0.72, 0.32)),  // Grassy crown
            (8.60, 1.8, 0.24, SIMD3(0.48, 0.43, 0.38)),  // Dramatic rocky peak
            (10.8, 0.35, 0.10, SIMD3(0.56, 0.50, 0.44))  // Peak tip
        ]

        let segments = 18
        var vertices: [IslandVertex] = []
        var indices: [UInt32] = []

        func radialOffset(ringIdx: Int, segIdx: Int, irr: Float) -> Float {
            let angle = Float(segIdx) / Float(segments) * Float.pi * 2.0
            let wave1 = sinf(angle * 3.0 + Float(ringIdx) * 0.7) * 0.55
            let wave2 = cosf(angle * 5.0 - Float(ringIdx) * 1.1) * 0.45
            return 1.0 + irr * (wave1 + wave2)
        }

        // Build per-triangle faceted vertices for bold low-poly Wind Waker cel facets.
        for r in 0..<(rings.count - 1) {
            let bottom = rings[r]
            let top = rings[r + 1]

            for s in 0..<segments {
                let nextS = (s + 1) % segments
                let a0 = Float(s) / Float(segments) * Float.pi * 2.0
                let a1 = Float(nextS) / Float(segments) * Float.pi * 2.0

                let r00 = bottom.radius * radialOffset(ringIdx: r, segIdx: s, irr: bottom.irregularity)
                let r01 = bottom.radius * radialOffset(ringIdx: r, segIdx: nextS, irr: bottom.irregularity)
                let r10 = top.radius * radialOffset(ringIdx: r + 1, segIdx: s, irr: top.irregularity)
                let r11 = top.radius * radialOffset(ringIdx: r + 1, segIdx: nextS, irr: top.irregularity)

                let p00 = SIMD3<Float>(cosf(a0) * r00, bottom.y, sinf(a0) * r00)
                let p01 = SIMD3<Float>(cosf(a1) * r01, bottom.y, sinf(a1) * r01)
                let p10 = SIMD3<Float>(cosf(a0) * r10, top.y, sinf(a0) * r10)
                let p11 = SIMD3<Float>(cosf(a1) * r11, top.y, sinf(a1) * r11)

                let facetColor = (bottom.color + top.color) * 0.5

                func appendTri(_ v0: SIMD3<Float>, _ v1: SIMD3<Float>, _ v2: SIMD3<Float>) {
                    let n = simd_normalize(simd_cross(v1 - v0, v2 - v0))
                    let base = UInt32(vertices.count)
                    let col = SIMD4<Float>(facetColor.x, facetColor.y, facetColor.z, 1.0)
                    let norm = SIMD4<Float>(n.x, n.y, n.z, 0.0)
                    vertices.append(IslandVertex(position: SIMD4<Float>(v0, 1), normal: norm, color: col))
                    vertices.append(IslandVertex(position: SIMD4<Float>(v1, 1), normal: norm, color: col))
                    vertices.append(IslandVertex(position: SIMD4<Float>(v2, 1), normal: norm, color: col))
                    indices.append(base)
                    indices.append(base + 1)
                    indices.append(base + 2)
                }

                appendTri(p00, p10, p01)
                appendTri(p01, p10, p11)
            }
        }

        return (vertices, indices)
    }

    static func buildIslandInstances() -> [IslandInstance] {
        [
            IslandInstance(
                posAndScale: SIMD4<Float>(-74, -0.3, -128, 1.45),
                rotationAndTint: SIMD4<Float>(0.4, 0.0, 0.25, 195.0)
            ),
            IslandInstance(
                posAndScale: SIMD4<Float>(84, -0.4, -158, 1.70),
                rotationAndTint: SIMD4<Float>(1.9, 0.2, 0.25, 195.0)
            ),
            IslandInstance(
                posAndScale: SIMD4<Float>(-54, -0.2, -55, 0.95),
                rotationAndTint: SIMD4<Float>(3.1, -0.1, 0.25, 195.0)
            ),
            IslandInstance(
                posAndScale: SIMD4<Float>(62, -0.2, -82, 1.15),
                rotationAndTint: SIMD4<Float>(4.4, 0.1, 0.25, 195.0)
            ),
            IslandInstance(
                posAndScale: SIMD4<Float>(-96, -0.3, -18, 1.25),
                rotationAndTint: SIMD4<Float>(2.5, 0.0, 0.25, 195.0)
            )
        ]
    }

    static func buildWindRibbons() -> (vertices: [RibbonVertex], indices: [UInt32]) {
        struct RibbonSpec {
            let origin: SIMD3<Float>
            let dir: SIMD3<Float>
            let length: Float
            let width: Float
            let curlRadius: Float
            let phase: Float
        }

        let specs: [RibbonSpec] = [
            RibbonSpec(origin: SIMD3(-16, 4.8, -24), dir: SIMD3(0.62, 0.06, 0.78), length: 16.0, width: 0.34, curlRadius: 1.15, phase: 0.0),
            RibbonSpec(origin: SIMD3(18, 6.2, -32), dir: SIMD3(-0.55, 0.04, 0.83), length: 18.0, width: 0.36, curlRadius: 1.25, phase: 1.3),
            RibbonSpec(origin: SIMD3(-26, 7.6, -46), dir: SIMD3(0.45, -0.02, 0.89), length: 21.0, width: 0.40, curlRadius: 1.35, phase: 2.7),
            RibbonSpec(origin: SIMD3(25, 7.2, -50), dir: SIMD3(-0.48, 0.03, 0.88), length: 20.0, width: 0.38, curlRadius: 1.25, phase: 4.1),
            RibbonSpec(origin: SIMD3(-12, 3.0, -15), dir: SIMD3(0.42, 0.05, 0.91), length: 12.5, width: 0.26, curlRadius: 0.90, phase: 5.4),
            RibbonSpec(origin: SIMD3(14, 3.4, -17), dir: SIMD3(-0.38, 0.04, 0.92), length: 13.0, width: 0.28, curlRadius: 0.95, phase: 6.7),
            RibbonSpec(origin: SIMD3(-34, 9.8, -68), dir: SIMD3(0.58, 0.02, 0.81), length: 24.0, width: 0.44, curlRadius: 1.45, phase: 7.9),
            RibbonSpec(origin: SIMD3(34, 10.2, -72), dir: SIMD3(-0.56, 0.02, 0.83), length: 23.0, width: 0.42, curlRadius: 1.40, phase: 9.2)
        ]

        var vertices: [RibbonVertex] = []
        var indices: [UInt32] = []
        let steps = 42

        for (ribbonIdx, spec) in specs.enumerated() {
            let forward = simd_normalize(spec.dir)
            let side = simd_normalize(simd_cross(SIMD3(0, 1, 0), forward))
            let up = simd_cross(forward, side)
            let baseVertexIndex = UInt32(vertices.count)

            for i in 0...steps {
                let u = Float(i) / Float(steps)
                let center: SIMD3<Float>
                if u < 0.72 {
                    let s = u / 0.72
                    let waveY = sinf(s * Float.pi * 2.0) * 0.55
                    let waveX = sinf(s * Float.pi * 1.5) * 0.95
                    center = spec.origin
                        + forward * (s * spec.length * 0.78)
                        + side * waveX
                        + up * waveY
                } else {
                    // Classic Wind Waker terminal spiral curl.
                    let anchor = spec.origin
                        + forward * (spec.length * 0.78)
                        + up * (sinf(Float.pi * 2.0) * 0.55)
                        + side * (sinf(Float.pi * 1.5) * 0.95)
                    let t = (u - 0.72) / 0.28
                    let theta = t * Float.pi * 2.35
                    let r = spec.curlRadius * (1.0 - 0.68 * t)
                    let curlCenter = anchor + up * spec.curlRadius
                    center = curlCenter + forward * (sinf(theta) * r) - up * (cosf(theta) * r)
                }

                // Taper width gently at start and tail.
                let envelope = sinf(u * Float.pi)
                let halfW = spec.width * (0.28 + 0.72 * envelope)
                let offset = up * halfW

                vertices.append(
                    RibbonVertex(
                        position: SIMD4<Float>(center - offset, Float(ribbonIdx)),
                        uvAndPhase: SIMD4<Float>(u, 0.0, spec.phase, spec.length)
                    )
                )
                vertices.append(
                    RibbonVertex(
                        position: SIMD4<Float>(center + offset, Float(ribbonIdx)),
                        uvAndPhase: SIMD4<Float>(u, 1.0, spec.phase, spec.length)
                    )
                )
            }

            for i in 0..<steps {
                let row = baseVertexIndex + UInt32(i * 2)
                indices.append(row)
                indices.append(row + 2)
                indices.append(row + 1)

                indices.append(row + 1)
                indices.append(row + 2)
                indices.append(row + 3)
            }
        }

        return (vertices, indices)
    }

    static func buildSprayInstances(count: Int = 48) -> [SprayInstance] {
        var instances: [SprayInstance] = []
        instances.reserveCapacity(count)

        for i in 0..<count {
            let f = Float(i)
            let fracX = fmodf(sinf(f * 12.9898) * 43758.5453, 1.0)
            let fracZ = fmodf(sinf(f * 78.233) * 19341.123, 1.0)
            let sx = (abs(fracX) * 2.0 - 1.0) * 22.0
            let sz = -4.0 - abs(fracZ) * 32.0
            let scale = 0.14 + 0.16 * abs(sinf(f * 3.17))
            let speed = 0.55 + 0.55 * abs(cosf(f * 2.41))
            let arcHeight = 0.65 + 0.85 * abs(sinf(f * 5.13))
            let lifeOffset = abs(sinf(f * 7.77))
            let sideBias = sinf(f * 4.33) * 1.4

            instances.append(
                SprayInstance(
                    originAndSeed: SIMD4<Float>(sx, sz, f * 0.73, scale),
                    params: SIMD4<Float>(speed, arcHeight, lifeOffset, sideBias)
                )
            )
        }

        return instances
    }
}
