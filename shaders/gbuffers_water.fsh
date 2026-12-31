#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform sampler2D tex;
uniform vec3 sunPosition;
uniform mat4 gbufferModelViewInverse;
uniform float frameTimeCounter;
uniform float alphaTestRef;

in vec2 texCoord;
in vec2 midTexCoord;
in vec2 lmCoord;
in vec4 tintColor;
in vec3 worldNormal;
in vec3 worldPos;
in float blockId;

vec3 computeWaterNormal(vec3 baseNormal, vec3 wp, float t) {
    #ifndef WATER_WAVES
    return baseNormal;
    #endif

    vec2 p = wp.xz;
    float e = 0.08;
    float h0 = fbm2D(p * 1.15 + vec2(t * 0.42, -t * 0.31))
             + 0.45 * fbm2D(p * 2.65 - vec2(t * 0.65, t * 0.52));
    float hx = fbm2D((p + vec2(e, 0.0)) * 1.15 + vec2(t * 0.42, -t * 0.31))
             + 0.45 * fbm2D((p + vec2(e, 0.0)) * 2.65 - vec2(t * 0.65, t * 0.52));
    float hz = fbm2D((p + vec2(0.0, e)) * 1.15 + vec2(t * 0.42, -t * 0.31))
             + 0.45 * fbm2D((p + vec2(0.0, e)) * 2.65 - vec2(t * 0.65, t * 0.52));

    float dx = (hx - h0) / e;
    float dz = (hz - h0) / e;

    vec3 ripple = vec3(-dx * 0.055, 0.0, -dz * 0.055);
    return normalize(baseNormal + ripple);
}

/* DRAWBUFFERS:0123 */
void main() {
    vec4 albedo = texture2D(tex, texCoord) * tintColor;
    bool isWater = abs(blockId - 10001.0) < 0.5;
    bool isPortal = abs(blockId - 10006.0) < 0.5;
    bool isGlass = abs(blockId - 10008.0) < 0.5;

    if (!isGlass && albedo.a < 0.02) {
        discard;
    }

    vec3 n = normalize(worldNormal);
    float blockLight = clamp((lmCoord.x - 0.03125) / 0.9375, 0.0, 1.0);
    float skyLight = clamp((lmCoord.y - 0.03125) / 0.9375, 0.0, 1.0);

    if (isWater) {
        n = computeWaterNormal(n, worldPos, frameTimeCounter);
        // Write realistic lit water into colortex0 so water viewed THROUGH glass/ice obscures the seabed properly
        // (direct water views still read crisp opaque colortex5 in composite.fsh for full refraction & caustics!)
        vec3 sunWorld = normalize(mat3(gbufferModelViewInverse) * sunPosition);
        float day = smoothstep(-0.10, 0.25, sunWorld.y);
        vec3 waterCol = mix(vec3(0.012, 0.032, 0.055), vec3(0.045, 0.175, 0.245), day) * max(skyLight, 0.22);
        gl_FragData[0] = vec4(waterCol, 0.72);
        gl_FragData[1] = vec4(n * 0.5 + 0.5, 1.0);
        gl_FragData[2] = vec4(blockLight, skyLight, 0.98, 1.00);
        gl_FragData[3] = vec4(albedo.rgb, 0.85);
    } else if (isGlass) {
        // Seamless Glass: sample the center of the tile (midTexCoord) to completely remove 1px grid borders/dividers!
        vec4 centerSample = texture2D(tex, midTexCoord) * tintColor;
        vec3 glassColor;
        float glassAlpha;
        if (centerSample.a < 0.08) {
            // Clear glass / glass pane: crystal clear seamless architectural sheet
            glassColor = vec3(0.88, 0.96, 0.99);
            glassAlpha = 0.07;
        } else {
            // Stained glass / tinted glass: smooth uniform tint without block borders
            glassColor = centerSample.rgb;
            glassAlpha = clamp(centerSample.a * 0.65, 0.14, 0.65);
        }
        gl_FragData[0] = vec4(srgbToLinear(glassColor), 0.01);
        gl_FragData[1] = vec4(n * 0.5 + 0.5, 1.0);
        gl_FragData[2] = vec4(blockLight, skyLight, 0.96, 0.93);
        gl_FragData[3] = vec4(glassColor, glassAlpha);
    } else if (isPortal) {
        gl_FragData[0] = vec4(srgbToLinear(albedo.rgb) * 3.5, albedo.a);
        gl_FragData[1] = vec4(n * 0.5 + 0.5, 1.0);
        gl_FragData[2] = vec4(1.0, skyLight, 0.50, 0.85);
        gl_FragData[3] = vec4(albedo.rgb, albedo.a);
    } else {
        // Ice, slime, modded translucent blocks
        vec3 litTranslucent = srgbToLinear(albedo.rgb) * max(skyLight * 0.85 + blockLight * 0.65, 0.18);
        gl_FragData[0] = vec4(litTranslucent, albedo.a);
        gl_FragData[1] = vec4(n * 0.5 + 0.5, 1.0);
        gl_FragData[2] = vec4(blockLight, skyLight, 0.92, 0.95);
        gl_FragData[3] = vec4(albedo.rgb, albedo.a);
    }
}
