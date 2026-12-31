#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform sampler2D tex;
uniform vec3 cameraPosition;
uniform float frameTimeCounter;
uniform float alphaTestRef;

in vec2 texCoord;
in vec2 lmCoord;
in vec4 tintColor;
in vec3 worldNormal;
in vec3 worldPos;
in float blockId;

vec3 computeStoneReliefNormal(vec3 baseNormal, vec3 wp, float texLuma, out float creviceAo, out float mineralSparkle) {
    vec3 absN = abs(baseNormal);
    vec2 faceUv;
    vec3 tDir, bDir;
    if (absN.y > 0.5) {
        faceUv = wp.xz;
        tDir = vec3(1.0, 0.0, 0.0);
        bDir = vec3(0.0, 0.0, 1.0);
    } else if (absN.x > 0.5) {
        faceUv = wp.zy;
        tDir = vec3(0.0, 0.0, 1.0);
        bDir = vec3(0.0, 1.0, 0.0);
    } else {
        faceUv = wp.xy;
        tDir = vec3(1.0, 0.0, 0.0);
        bDir = vec3(0.0, 1.0, 0.0);
    }

    float camDist = length(wp - cameraPosition);
    float fade = 1.0 - smoothstep(18.0, 56.0, camDist);
    if (fade <= 0.005) {
        creviceAo = 1.0;
        mineralSparkle = 0.0;
        return baseNormal;
    }

    // 1. Atlas-safe texture luminance height-to-normal (carves cobble, bricks, deepslate, stone cracks in 3D!)
    vec3 dPdx = dFdx(wp);
    vec3 dPdy = dFdy(wp);
    float dHdx = dFdx(texLuma);
    float dHdy = dFdy(texLuma);

    vec3 texPerturb = vec3(0.0);
    vec3 r1 = cross(dPdy, baseNormal);
    vec3 r2 = cross(baseNormal, dPdx);
    float det = dot(dPdx, r1);
    if (abs(det) > 0.00001 && length(dPdx) < 0.35 && length(dPdy) < 0.35) {
        vec3 surfGrad = sign(det) * (dHdx * r1 + dHdy * r2) / max(abs(det), 0.0002);
        float gradLen = length(surfGrad);
        if (gradLen > 1.8) {
            surfGrad *= 1.8 / gradLen;
        }
        texPerturb = -surfGrad * 0.44;
    }

    // 2. Analytical world-space procedural rock grain & micro-fractures (zero atlas bleed!)
    float e = 0.012;
    float r0 = fbm2D(faceUv * 6.5) * 0.65 + valueNoise2D(faceUv * 22.0) * 0.35;
    float rx = fbm2D((faceUv + vec2(e, 0.0)) * 6.5) * 0.65 + valueNoise2D((faceUv + vec2(e, 0.0)) * 22.0) * 0.35;
    float ry = fbm2D((faceUv + vec2(0.0, e)) * 6.5) * 0.65 + valueNoise2D((faceUv + vec2(0.0, e)) * 22.0) * 0.35;
    float drx = (rx - r0) / e;
    float dry = (ry - r0) / e;
    vec3 rockPerturb = -(tDir * drx + bDir * dry) * 0.020;

    vec3 perturbed = normalize(baseNormal + (texPerturb + rockPerturb) * fade);

    // Subtle crevice micro-AO and fine mineral crystal roughness variation
    creviceAo = mix(1.0, mix(0.84, 1.05, smoothstep(0.18, 0.74, r0 * 0.55 + texLuma * 0.45)), fade);
    mineralSparkle = smoothstep(0.74, 0.94, valueNoise2D(faceUv * 28.0)) * fade;
    return perturbed;
}

vec2 lavaVoronoi(vec2 x, float t) {
    vec2 n = floor(x);
    vec2 f = fract(x);
    float md = 8.0;
    float md2 = 8.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 o = vec2(hash12(n + g), hash12(n + g + vec2(19.1, 7.3)));
            o = 0.5 + 0.42 * sin(t * 0.45 + 6.2831 * o);
            vec2 r = g + o - f;
            float d = dot(r, r);
            if (d < md) {
                md2 = md;
                md = d;
            } else if (d < md2) {
                md2 = d;
            }
        }
    }
    return vec2(sqrt(md), sqrt(md2) - sqrt(md));
}

// Procedural Molten Lava (auto-detects still pools, sloped flowing streams, and vertical waterfalls!)
vec3 computeCustomLava(vec3 wp, vec3 baseNormal, float t, out float heatOut) {
    bool isWaterfall = abs(baseNormal.y) < 0.72;
    float slopeLen = length(baseNormal.xz);
    bool isSlopedStream = (!isWaterfall) && (slopeLen > 0.045);
    bool flowing = isWaterfall || isSlopedStream;

    vec2 uv;
    if (isWaterfall) {
        // Side waterfall: flow straight downward along world Y
        float horiz = (abs(baseNormal.x) > abs(baseNormal.z)) ? wp.z : wp.x;
        uv = vec2(horiz, wp.y);
    } else if (isSlopedStream) {
        // Sloped lava stream: align flow axis with exact downstream slope vector!
        vec2 flowDir = baseNormal.xz / slopeLen;
        vec2 flowPerp = vec2(-flowDir.y, flowDir.x);
        uv = vec2(dot(wp.xz, flowPerp), -dot(wp.xz, flowDir));
    } else {
        uv = wp.xz;
    }

    vec3 linearCol;

    #if LAVA_STYLE == 1
    // Style 1: Volcanic Basalt Crust + Incandescent Cracks
    vec2 p = uv * 1.15;
    if (flowing) {
        p.x *= 1.65;
        p.y *= 0.72;
        p.y += t * 0.85;
        p.x += sin(p.y * 1.4 - t * 1.1) * 0.25;
    } else {
        vec2 drift = vec2(fbm2D(p * 0.6 + t * 0.06), fbm2D(p * 0.6 - t * 0.05 + 5.2));
        p += (drift - 0.5) * 0.55;
    }
    vec2 vor = lavaVoronoi(p * 1.35, t);
    float crackWidth = flowing ? 0.24 : 0.15;
    float crack = 1.0 - smoothstep(0.01, crackWidth, vor.y);
    float heatNoise = fbm2D(p * 2.2 - vec2(0.0, flowing ? t * 1.3 : t * 0.2));
    float core = pow(crack, flowing ? 1.1 : 1.45) * (0.75 + 0.55 * heatNoise);
    float rockTex = fbm2D(p * 5.0);
    vec3 crust = vec3(0.035, 0.028, 0.030) * (0.7 + 0.6 * rockTex);
    vec3 deepRed = vec3(0.75, 0.10, 0.02);
    vec3 moltenOrange = vec3(1.00, 0.36, 0.05);
    vec3 whiteHot = vec3(1.00, 0.82, 0.36);
    vec3 magma = mix(deepRed, moltenOrange, smoothstep(0.15, 0.62, core));
    magma = mix(magma, whiteHot, smoothstep(0.65, 1.02, core));
    float rimGlow = (1.0 - smoothstep(0.0, 0.32, vor.y)) * 0.28;
    linearCol = crust + deepRed * rimGlow + magma * crack;
    heatOut = saturate(crack * (0.55 + 0.45 * core) * (flowing ? 1.15 : 0.95));

    #elif LAVA_STYLE == 3
    // Style 3: Enhanced Voxel RTX 16x16 Lava
    vec2 grid = flowing ? vec2(16.0, 12.0) : vec2(16.0, 16.0);
    vec2 qUv = floor(uv * grid) / grid;
    vec2 p = qUv * 1.35;
    if (flowing) {
        p.x *= 1.5;
        p.y *= 0.65;
        float stepTime = floor(t * 10.0) / 10.0;
        p.y += stepTime * 1.15;
    } else {
        float stepTime = floor(t * 8.0) / 8.0;
        p += vec2(sin(stepTime * 0.6) * 0.12, cos(stepTime * 0.5) * 0.12);
    }
    float n1 = fbm2D(p * 1.6 + vec2(0.0, flowing ? 0.0 : t * 0.14));
    float bubble = valueNoise2D(p * 3.2 - vec2(t * 0.25, t * 0.30));
    float cell = hash12(floor(qUv * grid) + floor(t * (flowing ? 4.0 : 1.5)) * 0.01);
    float temp = clamp(n1 * 0.72 + bubble * 0.35 + (cell - 0.5) * 0.12, 0.0, 1.0);
    vec3 coolCrust = vec3(0.20, 0.035, 0.012);
    vec3 midOrange = vec3(0.88, 0.24, 0.03);
    vec3 hotYellow = vec3(1.00, 0.58, 0.09);
    vec3 peak = vec3(1.00, 0.88, 0.42);
    linearCol = mix(coolCrust, midOrange, smoothstep(0.22, 0.48, temp));
    linearCol = mix(linearCol, hotYellow, smoothstep(0.46, 0.74, temp));
    linearCol = mix(linearCol, peak, smoothstep(0.75, 0.94, temp));
    vec2 cellF = fract(uv * grid);
    float pxEdge = min(min(cellF.x, 1.0 - cellF.x), min(cellF.y, 1.0 - cellF.y));
    linearCol *= mix(0.88, 1.03, smoothstep(0.0, 0.14, pxEdge));
    heatOut = saturate(smoothstep(0.20, 0.95, temp));

    #else
    // Style 2 (Default): Molten Fluid Incandescent Lava (rich swirling red -> orange -> golden hot core)
    vec2 p = uv * 1.12;
    if (flowing) {
        p.x *= 1.85;
        p.y *= 0.65;
        p.y += t * 1.25;
    }
    float w1 = fbm2D(p * 1.3 + vec2(0.0, flowing ? t * 0.55 : t * 0.18));
    float w2 = fbm2D(p * 2.4 + vec2(w1 * 1.3, flowing ? t * 0.90 : -t * 0.22));
    float swirl = fbm2D(p * 1.6 + vec2(w2 * 1.4, -w1 * 1.1));

    float temp = clamp(swirl * 0.72 + w2 * 0.45 + (flowing ? 0.08 : 0.0), 0.0, 1.15);

    vec3 darkRed = vec3(0.24, 0.025, 0.008);
    vec3 brightRed = vec3(0.82, 0.14, 0.02);
    vec3 golden = vec3(1.00, 0.46, 0.07);
    vec3 hotCore = vec3(1.00, 0.84, 0.36);

    linearCol = mix(darkRed, brightRed, smoothstep(0.22, 0.48, temp));
    linearCol = mix(linearCol, golden, smoothstep(0.45, 0.74, temp));
    linearCol = mix(linearCol, hotCore, smoothstep(0.74, 1.00, temp));

    float streak = 0.0;
    if (flowing) {
        streak = pow(smoothstep(0.56, 0.90, valueNoise2D(vec2(p.x * 3.0, p.y * 0.8 + t * 0.9))), 2.0);
        linearCol = mix(linearCol, hotCore, streak * 0.55);
    }
    heatOut = saturate(smoothstep(0.25, 0.98, temp) + streak * 0.30);
    #endif

    return linearToSrgb(saturate(linearCol));
}

/* DRAWBUFFERS:012 */
void main() {
    vec4 albedo = texture2D(tex, texCoord) * tintColor;
    if (albedo.a < max(alphaTestRef, 0.1)) {
        discard;
    }

    vec3 n = normalize(worldNormal);
    float blockLight = clamp((lmCoord.x - 0.03125) / 0.9375, 0.0, 1.0);
    float skyLight = clamp((lmCoord.y - 0.03125) / 0.9375, 0.0, 1.0);

    // Derive physical PBR smoothness & material type from block.properties + texture luminance
    float luma = luminance(albedo.rgb);
    float smoothness = clamp(0.06 + luma * 0.14, 0.04, 0.28);
    float matId = 0.0;

    if (abs(blockId - 10002.0) < 0.5) {
        // Foliage / Grass / Leaves -> Subsurface Scattering
        matId = 0.15;
        smoothness = 0.08;
    } else if (abs(blockId - 10003.0) < 0.5) {
        // Metals, Gems, Polished Stone -> Ray-Traced Glossy/Mirror Reflections
        matId = 0.35;
        smoothness = clamp(0.62 + luma * 0.32, 0.55, 0.95);
    } else if (abs(blockId - 10004.0) < 0.5) {
        // Warm Emissives (torches, glowstone, fire, lanterns, magma)
        matId = 0.52;
        smoothness = 0.25;
    } else if (abs(blockId - 10005.0) < 0.5) {
        // Cool / Cyan Emissives (sea lantern, soul fire, beacon, end rod)
        matId = 0.70;
        smoothness = 0.45;
    } else if (abs(blockId - 10006.0) < 0.5) {
        // Purple / Red Emissives (redstone, amethyst cluster, crying obsidian)
        matId = 0.85;
        smoothness = 0.40;
    } else if (abs(blockId - 10007.0) < 0.5) {
        // Opaque Ice / Packed Ice
        matId = 0.35;
        smoothness = 0.82;
    } else if (abs(blockId - 10009.0) < 0.5) {
        // Stone, Cobble, Bricks, Deepslate & Natural Rock -> 3D PBR Relief & Mineral Micro-Detail
        #ifdef STONE_PBR_RELIEF
        float creviceAo = 1.0;
        float mineralSparkle = 0.0;
        n = computeStoneReliefNormal(n, worldPos, luma, creviceAo, mineralSparkle);
        albedo.rgb = saturate(albedo.rgb * creviceAo);
        smoothness = clamp(0.08 + luma * 0.16 + mineralSparkle * 0.26, 0.05, 0.48);
        #endif
    } else if (abs(blockId - 10010.0) < 0.5) {
        // Custom Procedural Molten Lava (still pools, sloped streams & waterfalls)
        float heat = 0.5;
        albedo.rgb = computeCustomLava(worldPos, n, frameTimeCounter, heat);
        matId = 0.60;
        smoothness = heat; // Pass temperature heat in smoothness channel for HDR lava glow!
    } else if (abs(blockId - 10011.0) < 0.5) {
        // 3D Protruding Ore Blocks: crystal pixels get glossy gem specular + subtle glint, rock keeps 3D stone PBR!
        float maxC = max(albedo.r, max(albedo.g, albedo.b));
        float minC = min(albedo.r, min(albedo.g, albedo.b));
        float chroma = maxC - minC;
        bool isGemCrystal = (chroma > 0.12) || (luma > 0.58);
        if (isGemCrystal) {
            smoothness = 0.82;
            matId = (chroma > 0.18) ? 0.42 : 0.35; // Subtle crystalline shimmer on colored gems (diamond, emerald, gold, redstone, lapis)
        } else {
            #ifdef STONE_PBR_RELIEF
            float creviceAo = 1.0;
            float mineralSparkle = 0.0;
            n = computeStoneReliefNormal(n, worldPos, luma, creviceAo, mineralSparkle);
            albedo.rgb = saturate(albedo.rgb * creviceAo);
            smoothness = clamp(0.08 + luma * 0.16 + mineralSparkle * 0.22, 0.05, 0.44);
            #endif
        }
    } else if (blockLight > 0.94 && luma > 0.52) {
        // Auto-detect modded emissive blocks (Dawn of Time lanterns, Biomes We've Gone glow blocks, etc.)
        matId = 0.52;
        smoothness = 0.25;
    }

    gl_FragData[0] = vec4(albedo.rgb, 1.0);
    gl_FragData[1] = vec4(n * 0.5 + 0.5, 0.25);
    gl_FragData[2] = vec4(blockLight, skyLight, smoothness, matId);
}
