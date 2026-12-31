#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform sampler2D tex;
uniform vec3 cameraPosition;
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
        // Warm Emissives (torches, glowstone, lava, fire, lanterns, magma)
        matId = 0.55;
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
    } else if (blockLight > 0.94 && luma > 0.52) {
        // Auto-detect modded emissive blocks (Dawn of Time lanterns, Biomes We've Gone glow blocks, etc.)
        matId = 0.55;
        smoothness = 0.25;
    }

    gl_FragData[0] = vec4(albedo.rgb, 1.0);
    gl_FragData[1] = vec4(n * 0.5 + 0.5, 0.25);
    gl_FragData[2] = vec4(blockLight, skyLight, smoothness, matId);
}
