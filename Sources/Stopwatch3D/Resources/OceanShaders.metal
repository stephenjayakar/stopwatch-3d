#include <metal_stdlib>
using namespace metal;

constant float PI = 3.14159265359;
constant float OCEAN_PERIOD = 256.0;
constant float TWO_PI_OVER_PERIOD = (2.0 * PI) / OCEAN_PERIOD;

struct FrameUniforms {
    float4x4 viewProjectionMatrix;
    float4x4 invViewProjectionMatrix;
    float4 cameraPosAndTime;      // xyz = camPos, w = time
    float4 sailAndMotion;         // x = sailOffsetZ (mod 256), y = runningFactor (0..1), z = waveAmpScale, w = rawSailMod2048
    float4 sunDirAndPomodoro;     // xyz = sunDir, w = pomodoroProgress (0..1)
    float4 viewportAndFog;        // x = width, y = height, z = fogStart, w = fogEnd
};

struct OceanVertex {
    float4 data; // x = localX, y = localZ, z = u, w = v
};

struct CloudInstance {
    float4 posAndScale;     // xyz = basePos, w = scale
    float4 stretchAndPhase; // xyz = stretch, w = phase
};

struct IslandVertex {
    float4 position;
    float4 normal;
    float4 color;
};

struct IslandInstance {
    float4 posAndScale;     // x = worldX, y = baseY, z = initialZ, w = scale
    float4 rotationAndTint; // x = yaw, y = tintWarmth, z = scrollSpeedMul, w = zSpanPeriod
};

struct RibbonVertex {
    float4 position;   // xyz = pos, w = ribbonIdx
    float4 uvAndPhase; // x = u, y = v, z = phase, w = lengthFactor
};

struct SprayInstance {
    float4 originAndSeed; // x = baseX, y = baseZ, z = seed, w = scale
    float4 params;        // x = speed, y = arcHeight, z = lifeOffset, w = sideBias
};

inline float toonStep(float edge, float value) {
    float w = max(fwidth(value) * 1.15, 0.008);
    return smoothstep(edge - w, edge + w, value);
}

inline float3 applyActiveColorState(float3 col, float running) {
    float luma = dot(col, float3(0.2126, 0.7152, 0.0722));
    float3 greyed = float3(luma) * float3(0.84, 0.87, 0.91) * 0.78;
    return mix(greyed, col, smoothstep(0.0, 1.0, running));
}

inline float3 skyHorizonColor(float pomodoroProgress) {
    float3 baseHorizon = float3(0.64, 0.92, 0.99);
    float3 warmHorizon = float3(0.84, 0.93, 0.89);
    return mix(baseHorizon, warmHorizon, smoothstep(0.45, 1.0, pomodoroProgress) * 0.45);
}

inline float3 evaluateSkyColor(float3 rayDir, float3 sunDir, float pomodoroProgress) {
    float h = clamp(rayDir.y, -0.08, 1.0);
    float warmth = smoothstep(0.45, 1.0, pomodoroProgress);

    float3 zenith = mix(float3(0.08, 0.46, 0.90), float3(0.11, 0.42, 0.86), warmth * 0.45);
    float3 midSky = mix(float3(0.24, 0.72, 0.98), float3(0.30, 0.74, 0.96), warmth * 0.35);
    float3 horizon = skyHorizonColor(pomodoroProgress);

    float3 col = mix(horizon, midSky, pow(clamp(h * 1.35, 0.0, 1.0), 0.58));
    col = mix(col, zenith, smoothstep(0.18, 0.88, h));

    // Soft bright atmospheric band right along the sea horizon.
    float horizonGlow = exp(-abs(h) * 15.0);
    col = mix(col, float3(0.82, 0.97, 1.00), horizonGlow * 0.38);

    // Wind Waker stylized cel-shaded sun + crisp halo rings.
    float sunDot = dot(normalize(rayDir), normalize(sunDir));
    float core = smoothstep(0.9968, 0.9977, sunDot);
    float innerHalo = smoothstep(0.9885, 0.9905, sunDot);
    float outerHalo = smoothstep(0.9660, 0.9720, sunDot);
    float wideBloom = pow(max(sunDot, 0.0), 16.0);

    col += float3(1.00, 0.94, 0.74) * wideBloom * (0.20 + 0.14 * warmth);
    col = mix(col, float3(0.99, 0.98, 0.84), outerHalo * 0.22);
    col = mix(col, float3(1.00, 0.97, 0.82), innerHalo * 0.42);
    col = mix(col, float3(1.00, 0.99, 0.93), core);

    return col;
}

struct GerstnerSample {
    float3 position;
    float3 normal;
    float waveHeight;
    float crestFactor;
};

// Periodic 6-wave Gerstner displacement: all wave vectors are integer multiples of 2*PI/256,
// guaranteeing 100% seamless repetition across fmod(sailOffsetZ, 256.0).
inline GerstnerSample evaluateOcean(float2 worldXZ, float time, float ampScale) {
    const float2 intFreqs[6] = {
        float2(  1.0,  6.0),
        float2( -4.0,  8.0),
        float2(  5.0, 11.0),
        float2( -9.0, 17.0),
        float2( 14.0, 26.0),
        float2(-21.0, 41.0)
    };
    const float steepnesses[6] = { 0.34, 0.27, 0.22, 0.17, 0.12, 0.08 };
    const float amplitudes[6]  = { 0.72, 0.44, 0.26, 0.14, 0.075, 0.038 };
    const float speedMults[6]  = { 1.00, 1.08, 1.15, 1.22, 1.28, 1.35 };

    float3 disp = float3(worldXZ.x, 0.0, worldXZ.y);
    float3 tangent = float3(1.0, 0.0, 0.0);
    float3 bitangent = float3(0.0, 0.0, 1.0);
    float convergence = 0.0;

    for (int i = 0; i < 6; ++i) {
        float2 k = intFreqs[i] * TWO_PI_OVER_PERIOD;
        float kLen = length(k);
        float2 dir = k / kLen;
        float amp = amplitudes[i] * ampScale;
        float steep = steepnesses[i];
        float omega = sqrt(9.8 * kLen) * speedMults[i];
        float phase = dot(k, worldXZ) - omega * time;

        float s = sin(phase);
        float c = cos(phase);

        disp.x += dir.x * (steep * amp) * c;
        disp.z += dir.y * (steep * amp) * c;
        disp.y += amp * s;

        float wa = kLen * amp;
        tangent += float3(
            -dir.x * dir.x * steep * wa * s,
             dir.x * wa * c,
            -dir.x * dir.y * steep * wa * s
        );
        bitangent += float3(
            -dir.x * dir.y * steep * wa * s,
             dir.y * wa * c,
            -dir.y * dir.y * steep * wa * s
        );

        convergence += steep * s;
    }

    GerstnerSample outSample;
    outSample.position = disp;
    outSample.normal = normalize(cross(bitangent, tangent));
    outSample.waveHeight = disp.y;
    outSample.crestFactor = clamp((disp.y * 0.65) + (convergence * 0.48), -0.4, 1.4);
    return outSample;
}

// -----------------------------------------------------------------------------
// Pass 1: Sky Dome
// -----------------------------------------------------------------------------
struct SkyOut {
    float4 clipPos [[position]];
    float2 ndc;
};

vertex SkyOut skyVertex(uint vid [[vertex_id]]) {
    float2 pos[3] = {
        float2(-1.0, -1.0),
        float2( 3.0, -1.0),
        float2(-1.0,  3.0)
    };
    SkyOut out;
    out.clipPos = float4(pos[vid], 0.99999, 1.0);
    out.ndc = pos[vid];
    return out;
}

fragment float4 skyFragment(
    SkyOut in [[stage_in]],
    constant FrameUniforms& frame [[buffer(0)]]
) {
    float4 worldPt = frame.invViewProjectionMatrix * float4(in.ndc, 0.5, 1.0);
    float3 worldPos = worldPt.xyz / worldPt.w;
    float3 rayDir = normalize(worldPos - frame.cameraPosAndTime.xyz);
    float3 col = evaluateSkyColor(rayDir, frame.sunDirAndPomodoro.xyz, frame.sunDirAndPomodoro.w);
    col = applyActiveColorState(col, frame.sailAndMotion.y);
    return float4(col, 1.0);
}

// -----------------------------------------------------------------------------
// Pass 2: Cel-Shaded 3D Cumulus Clouds
// -----------------------------------------------------------------------------
struct CloudOut {
    float4 clipPos [[position]];
    float3 worldNormal;
    float3 worldPos;
    float localY;
};

vertex CloudOut cloudVertex(
    const device float4* vertices [[buffer(0)]],
    const device CloudInstance* instances [[buffer(1)]],
    constant FrameUniforms& frame [[buffer(2)]],
    uint vid [[vertex_id]],
    uint iid [[instance_id]]
) {
    float4 spherePt = vertices[vid];
    CloudInstance inst = instances[iid];

    float t = frame.cameraPosAndTime.w;
    float driftX = fmod(inst.posAndScale.x + t * 0.85 + 170.0, 340.0) - 170.0;
    float bobY = sin(t * 0.42 + inst.stretchAndPhase.w) * 0.25;

    float3 localPos = spherePt.xyz * inst.stretchAndPhase.xyz * inst.posAndScale.w;
    // Slightly flatten bottoms of Wind Waker clouds.
    if (localPos.y < 0.0) {
        localPos.y *= 0.58;
    }

    float3 worldPos = float3(driftX, inst.posAndScale.y + bobY, inst.posAndScale.z) + localPos;
    float3 worldNormal = normalize(spherePt.xyz / max(inst.stretchAndPhase.xyz, float3(0.2)));

    CloudOut out;
    out.clipPos = frame.viewProjectionMatrix * float4(worldPos, 1.0);
    out.worldNormal = worldNormal;
    out.worldPos = worldPos;
    out.localY = spherePt.y;
    return out;
}

fragment float4 cloudFragment(
    CloudOut in [[stage_in]],
    constant FrameUniforms& frame [[buffer(0)]]
) {
    float3 N = normalize(in.worldNormal);
    float3 L = normalize(frame.sunDirAndPomodoro.xyz);
    float ndl = dot(N, L) * 0.65 + in.localY * 0.35;

    float band1 = toonStep(-0.08, ndl);
    float band2 = toonStep(0.32, ndl);

    float3 shadowBellies = float3(0.66, 0.82, 0.96);
    float3 midWhite      = float3(0.91, 0.96, 1.00);
    float3 sunlitCream   = float3(1.00, 0.99, 0.95);

    float3 col = mix(shadowBellies, midWhite, band1);
    col = mix(col, sunlitCream, band2);

    float dist = length(in.worldPos - frame.cameraPosAndTime.xyz);
    float3 skyHorizon = skyHorizonColor(frame.sunDirAndPomodoro.w);
    float haze = smoothstep(105.0, 195.0, dist) * 0.55;
    col = mix(col, skyHorizon, haze);
    col = applyActiveColorState(col, frame.sailAndMotion.y);

    return float4(col, 1.0);
}

// -----------------------------------------------------------------------------
// Pass 3: Distant Low-Poly Great Sea Islands
// -----------------------------------------------------------------------------
struct IslandOut {
    float4 clipPos [[position]];
    float3 worldNormal;
    float3 worldPos;
    float3 baseColor;
};

vertex IslandOut islandVertex(
    const device IslandVertex* vertices [[buffer(0)]],
    const device IslandInstance* instances [[buffer(1)]],
    constant FrameUniforms& frame [[buffer(2)]],
    uint vid [[vertex_id]],
    uint iid [[instance_id]]
) {
    IslandVertex v = vertices[vid];
    IslandInstance inst = instances[iid];

    float yaw = inst.rotationAndTint.x;
    float cy = cos(yaw);
    float sy = sin(yaw);

    float3 p = v.position.xyz * inst.posAndScale.w;
    float3 rotatedP = float3(p.x * cy - p.z * sy, p.y, p.x * sy + p.z * cy);

    float3 n = v.normal.xyz;
    float3 rotatedN = normalize(float3(n.x * cy - n.z * sy, n.y, n.x * sy + n.z * cy));

    // Scroll islands smoothly past the flanks and wrap seamlessly.
    float span = inst.rotationAndTint.w; // 195
    float scrolledZ = fmod(inst.posAndScale.z + frame.sailAndMotion.w * inst.rotationAndTint.z + 175.0, span) - 175.0;

    float3 worldPos = float3(inst.posAndScale.x, inst.posAndScale.y, scrolledZ) + rotatedP;

    IslandOut out;
    out.clipPos = frame.viewProjectionMatrix * float4(worldPos, 1.0);
    out.worldNormal = rotatedN;
    out.worldPos = worldPos;
    out.baseColor = v.color.xyz;
    return out;
}

fragment float4 islandFragment(
    IslandOut in [[stage_in]],
    constant FrameUniforms& frame [[buffer(0)]]
) {
    float3 N = normalize(in.worldNormal);
    float3 L = normalize(frame.sunDirAndPomodoro.xyz);
    float ndl = dot(N, L);

    float litBand = toonStep(0.18, ndl);
    float rim = toonStep(0.62, ndl);
    float3 shaded = in.baseColor * mix(0.64, 1.06, litBand) + float3(0.06, 0.08, 0.05) * rim;

    float dist = length(in.worldPos - frame.cameraPosAndTime.xyz);
    float3 fogColor = mix(float3(0.45, 0.84, 0.97), skyHorizonColor(frame.sunDirAndPomodoro.w), 0.65);
    float haze = smoothstep(55.0, 175.0, dist);
    float3 col = mix(shaded, fogColor, clamp(haze, 0.18, 0.92));
    col = applyActiveColorState(col, frame.sailAndMotion.y);

    return float4(col, 1.0);
}

// -----------------------------------------------------------------------------
// Pass 4: Wind Waker 3D Ocean + Periodic Swirling Voronoi Foam Web
// -----------------------------------------------------------------------------
struct OceanOut {
    float4 clipPos [[position]];
    float3 worldPos;
    float3 worldNormal;
    float2 foamXZ;
    float waveHeight;
    float crestFactor;
    float viewDist;
};

inline float2 hash22Periodic(float2 cell, float period) {
    float2 wrapped = cell - period * floor(cell / period);
    float3 p3 = fract(float3(wrapped.xyx) * float3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

// Exact periodic Voronoi border distance (F2 - F1) for iconic Wind Waker cellular foam lace.
inline float voronoiEdgePeriodic(float2 uv, float period, float time) {
    float2 i = floor(uv);
    float2 f = fract(uv);

    float minDist1 = 8.0;
    float minDist2 = 8.0;

    for (int y = -1; y <= 1; ++y) {
        for (int x = -1; x <= 1; ++x) {
            float2 neighbor = float2(float(x), float(y));
            float2 rnd = hash22Periodic(i + neighbor, period);
            float2 point = 0.5 + 0.36 * sin(time * 1.15 + 6.283185 * rnd);
            float2 diff = neighbor + point - f;
            float dist = length(diff);

            if (dist < minDist1) {
                minDist2 = minDist1;
                minDist1 = dist;
            } else if (dist < minDist2) {
                minDist2 = dist;
            }
        }
    }

    return minDist2 - minDist1;
}

vertex OceanOut oceanVertex(
    const device OceanVertex* vertices [[buffer(0)]],
    constant FrameUniforms& frame [[buffer(1)]],
    uint vid [[vertex_id]]
) {
    OceanVertex v = vertices[vid];
    float sailOffsetZ = frame.sailAndMotion.x;
    float time = frame.cameraPosAndTime.w;
    float ampScale = frame.sailAndMotion.z;

    float2 sampleXZ = float2(v.data.x, v.data.y - sailOffsetZ);
    GerstnerSample wave = evaluateOcean(sampleXZ, time, ampScale);

    // Shift back into camera-relative world coordinates.
    float3 worldPos = float3(wave.position.x, wave.position.y, wave.position.z + sailOffsetZ);

    OceanOut out;
    out.clipPos = frame.viewProjectionMatrix * float4(worldPos, 1.0);
    out.worldPos = worldPos;
    out.worldNormal = wave.normal;
    out.foamXZ = sampleXZ;
    out.waveHeight = wave.waveHeight;
    out.crestFactor = wave.crestFactor;
    out.viewDist = length(worldPos - frame.cameraPosAndTime.xyz);
    return out;
}

fragment float4 oceanFragment(
    OceanOut in [[stage_in]],
    constant FrameUniforms& frame [[buffer(0)]]
) {
    float3 N = normalize(in.worldNormal);
    float3 V = normalize(frame.cameraPosAndTime.xyz - in.worldPos);
    float3 L = normalize(frame.sunDirAndPomodoro.xyz);
    float time = frame.cameraPosAndTime.w;
    float warmth = smoothstep(0.45, 1.0, frame.sunDirAndPomodoro.w);

    float ndl = dot(N, L);
    float fresnel = pow(1.0 - max(dot(N, V), 0.0), 3.0);

    // 3-band Wind Waker Great Sea cel-shaded palette.
    float3 deepTrough = float3(0.025, 0.255, 0.675);
    float3 midSea     = float3(0.055, 0.490, 0.895);
    float3 brightSwell = float3(0.115, 0.655, 0.965);
    float3 aquaCrest  = float3(0.165, 0.865, 0.945);

    float lightVal = ndl * 0.72 + in.waveHeight * 0.24;
    float bandMid = toonStep(0.24, lightVal);
    float bandBright = toonStep(0.56, lightVal);

    float3 water = mix(deepTrough, midSea, bandMid);
    water = mix(water, brightSwell, bandBright);

    // Backlit turquoise subsurface glow on high wave crests.
    float crestGlow = toonStep(0.58, in.crestFactor + 0.16 * max(dot(-V, L), 0.0));
    water = mix(water, aquaCrest, crestGlow * 0.62);

    // Fresnel sky tint along grazing angles.
    water = mix(water, float3(0.32, 0.82, 0.99), smoothstep(0.38, 0.88, fresnel) * 0.35);

    // Periodic swirling Wind Waker cellular foam web (32 & 48 cells per 256-unit period).
    float2 basePeriodUV = in.foamXZ / OCEAN_PERIOD;
    float2 swirlWarp1 = float2(
        sin(basePeriodUV.y * 2.0 * PI * 14.0 + time * 0.85),
        cos(basePeriodUV.x * 2.0 * PI * 14.0 - time * 0.75)
    ) * 0.014;
    float2 swirlWarp2 = float2(
        cos((basePeriodUV.x + basePeriodUV.y) * 2.0 * PI * 22.0 - time * 1.1),
        sin((basePeriodUV.x - basePeriodUV.y) * 2.0 * PI * 22.0 + time * 1.0)
    ) * 0.0045;
    float2 totalSwirl = swirlWarp1 + swirlWarp2;

    float2 uvPrimary = (basePeriodUV + totalSwirl) * 32.0;
    float edge1 = voronoiEdgePeriodic(uvPrimary, 32.0, time * 0.9);

    float2 uvSecondary = (basePeriodUV - totalSwirl * 0.8) * 48.0;
    float edge2 = voronoiEdgePeriodic(uvSecondary, 48.0, time * 1.15);

    float nearFade = 1.0 - smoothstep(42.0, 128.0, in.viewDist);
    float fineFade = 1.0 - smoothstep(20.0, 74.0, in.viewDist);

    // Crisp toon ink-style swirling foam lines + undulating organic web highlights.
    float lineWidth = 0.056 + 0.044 * clamp(in.crestFactor, 0.0, 1.0);
    float webPrimary = 1.0 - toonStep(lineWidth, edge1);
    float webSecondary = (1.0 - toonStep(0.044, edge2)) * fineFade * 0.50;
    float webMask = clamp(max(webPrimary, webSecondary), 0.0, 1.0) * nearFade;

    // Bright frothy whitecaps where steep crests curl over.
    float whitecapGate = toonStep(0.66, in.crestFactor + (0.14 - edge1) * 0.36 + 0.06);
    float whitecapMask = whitecapGate * (1.0 - smoothstep(65.0, 145.0, in.viewDist));

    float3 paleCyanFoam = float3(0.76, 0.97, 1.00);
    float3 pureFoam     = float3(0.97, 0.99, 1.00);

    water = mix(water, paleCyanFoam, webMask * 0.42);
    water = mix(water, pureFoam, webMask * 0.36);
    water = mix(water, pureFoam, whitecapMask * 0.86);

    // Crisp Wind Waker sun glint sparkles across sunlit wave facets.
    float3 H = normalize(L + V);
    float ndh = max(dot(N, H), 0.0);
    float glint = toonStep(0.968, ndh) * (0.45 + 0.55 * (1.0 - smoothstep(0.0, 0.25, edge1)));
    float3 glintColor = mix(float3(1.0, 0.99, 0.90), float3(1.0, 0.95, 0.78), warmth);
    water = mix(water, glintColor, glint * (1.0 - smoothstep(55.0, 135.0, in.viewDist)) * 0.85);

    // Seamless Wind Waker horizon blend matching sky horizon color.
    float fogFactor = smoothstep(frame.viewportAndFog.z, frame.viewportAndFog.w, in.viewDist);
    float3 horizon = skyHorizonColor(frame.sunDirAndPomodoro.w);
    water = mix(water, horizon, fogFactor);
    water = applyActiveColorState(water, frame.sailAndMotion.y);

    return float4(water, 1.0);
}

// -----------------------------------------------------------------------------
// Pass 5: Curled Wind Waker Wind Ribbons & Sea Spray
// -----------------------------------------------------------------------------
struct RibbonOut {
    float4 clipPos [[position]];
    float2 uv;
    float phase;
    float viewDist;
};

vertex RibbonOut ribbonVertex(
    const device RibbonVertex* vertices [[buffer(0)]],
    constant FrameUniforms& frame [[buffer(1)]],
    uint vid [[vertex_id]]
) {
    RibbonVertex v = vertices[vid];
    float t = frame.cameraPosAndTime.w;

    float3 pos = v.position.xyz;
    pos.y += sin(t * 2.2 + v.uvAndPhase.z + v.uvAndPhase.x * 5.0) * 0.28;
    pos.x += cos(t * 1.6 + v.uvAndPhase.z) * 0.28;

    RibbonOut out;
    out.clipPos = frame.viewProjectionMatrix * float4(pos, 1.0);
    out.uv = v.uvAndPhase.xy;
    out.phase = v.uvAndPhase.z;
    out.viewDist = length(pos - frame.cameraPosAndTime.xyz);
    return out;
}

fragment float4 ribbonFragment(
    RibbonOut in [[stage_in]],
    constant FrameUniforms& frame [[buffer(0)]]
) {
    float t = frame.cameraPosAndTime.w;
    float running = frame.sailAndMotion.y;
    float visibility = smoothstep(0.05, 0.65, running);
    if (visibility <= 0.001) {
        return float4(0.0);
    }

    // Animated traveling bright streak moving along u from 0 -> 1 into the curl.
    float cycle = fract(t * 0.58 + in.phase * 0.17);
    float head = cycle * 1.45 - 0.15;
    float trail = smoothstep(head - 0.42, head - 0.08, in.uv.x) * (1.0 - smoothstep(head - 0.02, head + 0.08, in.uv.x));

    // Fade softly across ribbon edges (v = 0..1) and ends (u = 0..1).
    float across = sin(in.uv.y * PI);
    float ends = smoothstep(0.0, 0.08, in.uv.x) * (1.0 - smoothstep(0.92, 1.0, in.uv.x));
    float alpha = trail * across * ends * 0.78 * visibility;
    alpha *= (1.0 - smoothstep(65.0, 115.0, in.viewDist));

    return float4(0.94, 0.99, 1.00, alpha);
}

struct SprayOut {
    float4 clipPos [[position]];
    float2 localQuad;
    float alpha;
};

vertex SprayOut sprayVertex(
    const device SprayInstance* instances [[buffer(0)]],
    constant FrameUniforms& frame [[buffer(1)]],
    uint vid [[vertex_id]],
    uint iid [[instance_id]]
) {
    // 6-vertex diamond/quad around center.
    const float2 quadOffsets[6] = {
        float2( 0.0,  1.0), float2(-1.0,  0.0), float2( 1.0,  0.0),
        float2(-1.0,  0.0), float2( 0.0, -1.0), float2( 1.0,  0.0)
    };

    SprayInstance inst = instances[iid];
    float t = frame.cameraPosAndTime.w;
    float running = frame.sailAndMotion.y;
    float sailOffsetZ = frame.sailAndMotion.x;
    float visibility = smoothstep(0.05, 0.65, running);

    float life = fract(t * inst.params.x * 1.05 + inst.params.z);
    float arc = 4.0 * life * (1.0 - life);

    float2 sampleXZ = float2(inst.originAndSeed.x, inst.originAndSeed.y - sailOffsetZ);
    GerstnerSample wave = evaluateOcean(sampleXZ, t, frame.sailAndMotion.z);

    float3 center = float3(
        inst.originAndSeed.x + inst.params.w * (life - 0.5),
        max(0.25, wave.position.y) + arc * inst.params.y * 1.05,
        inst.originAndSeed.y + life * 4.0
    );

    float3 camPos = frame.cameraPosAndTime.xyz;
    float3 toCam = normalize(camPos - center);
    float3 right = normalize(cross(float3(0.0, 1.0, 0.0), toCam));
    float3 up = cross(toCam, right);

    float size = inst.originAndSeed.w * (0.4 + 0.6 * sin(life * PI));
    float2 q = quadOffsets[vid];
    float3 worldPos = center + (right * q.x + up * q.y) * size;

    SprayOut out;
    out.clipPos = frame.viewProjectionMatrix * float4(worldPos, 1.0);
    out.localQuad = q;
    out.alpha = sin(life * PI) * smoothstep(0.05, 0.35, wave.crestFactor) * 0.72 * visibility;
    return out;
}

fragment float4 sprayFragment(SprayOut in [[stage_in]]) {
    float r = length(in.localQuad);
    float mask = 1.0 - smoothstep(0.65, 1.0, r);
    return float4(0.95, 0.99, 1.00, in.alpha * mask);
}
