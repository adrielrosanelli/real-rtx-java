#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform sampler2D tex;
uniform float alphaTestRef;

in vec2 texCoord;
in vec2 lmCoord;
in vec4 tintColor;
in vec3 worldNormal;
in vec3 worldPos;
in float blockId;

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
        // Opaque Ice / Packed Ice / Glass Frame
        matId = 0.35;
        smoothness = 0.82;
    } else if (blockLight > 0.94 && luma > 0.52) {
        // Auto-detect modded emissive blocks (Dawn of Time lanterns, Biomes We've Gone glow blocks, etc.)
        matId = 0.55;
        smoothness = 0.25;
    }

    gl_FragData[0] = vec4(albedo.rgb, 1.0);
    gl_FragData[1] = vec4(n * 0.5 + 0.5, 0.25);
    gl_FragData[2] = vec4(blockLight, skyLight, smoothness, matId);
}
