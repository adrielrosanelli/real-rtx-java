#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform sampler2D colortex0; // Direct lit HDR
uniform sampler2D colortex1; // World normal + mask
uniform sampler2D colortex3; // Raw RT GI + AO
uniform sampler2D colortex4; // Previous temporal RT GI history
uniform sampler2D colortex5; // Linear Albedo
uniform sampler2D depthtex0;

uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferPreviousModelView;
uniform mat4 gbufferPreviousProjection;
uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform float viewWidth;
uniform float viewHeight;

in vec2 texCoord;

/* DRAWBUFFERS:045 */
void main() {
    float depth = texture2D(depthtex0, texCoord).r;
    vec3 directLit = texture2D(colortex0, texCoord).rgb;
    vec4 normalData = texture2D(colortex1, texCoord);

    if (depth >= 0.9999 || normalData.a < 0.05) {
        gl_FragData[0] = vec4(directLit, 1.0);
        gl_FragData[1] = vec4(0.0, 0.0, 0.0, 1.0);
        gl_FragData[2] = vec4(directLit, 1.0);
        return;
    }

    vec3 centerNormal = normalize(normalData.rgb * 2.0 - 1.0);
    vec3 viewPos = screenToViewPos(texCoord, depth, gbufferProjectionInverse);
    float centerDist = length(viewPos);
    bool isHand = (normalData.a > 0.65 && normalData.a < 0.85);

    // 1. Edge-Aware 3x3 Bilateral Spatial Denoiser over raw RT GI & AO
    vec2 texel = vec2(1.0 / viewWidth, 1.0 / viewHeight);
    vec4 centerGi = texture2D(colortex3, texCoord);
    vec4 giSum = centerGi;
    float weightSum = 1.0;

    vec3 minGi = centerGi.rgb;
    vec3 maxGi = centerGi.rgb;

    if (!isHand) {
        for (int dy = -1; dy <= 1; dy++) {
            for (int dx = -1; dx <= 1; dx++) {
                if (dx == 0 && dy == 0) continue;
                vec2 uv = clamp(texCoord + vec2(float(dx), float(dy)) * texel * 2.0, vec2(0.001), vec2(0.999));
                float sd = texture2D(depthtex0, uv).r;
                if (sd >= 0.9999) continue;

                vec4 sNormData = texture2D(colortex1, uv);
                vec3 sNorm = normalize(sNormData.rgb * 2.0 - 1.0);
                float sDist = length(screenToViewPos(uv, sd, gbufferProjectionInverse));

                float wNorm = pow(max(0.0, dot(centerNormal, sNorm)), 16.0);
                float depthRel = abs(centerDist - sDist) / max(centerDist * 0.08, 0.15);
                float wDepth = exp(-depthRel * depthRel);
                float w = wNorm * wDepth;

                vec4 sGi = texture2D(colortex3, uv);
                giSum += sGi * w;
                weightSum += w;
                minGi = min(minGi, sGi.rgb);
                maxGi = max(maxGi, sGi.rgb);
            }
        }
    }

    vec4 spatialGi = giSum / weightSum;

    // 2. Motion-Compensated Temporal Reprojection Accumulation (eliminates remaining GI noise cleanly!)
    vec4 finalGi = spatialGi;
    if (!isHand) {
        vec3 playerPos = viewToPlayerPos(viewPos, gbufferModelViewInverse);
        vec3 prevPlayerPos = playerPos + (cameraPosition - previousCameraPosition);
        vec4 prevClip = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(prevPlayerPos, 1.0));
        vec2 prevUv = (prevClip.xy / prevClip.w) * 0.5 + 0.5;

        if (prevUv.x > 0.002 && prevUv.x < 0.998 && prevUv.y > 0.002 && prevUv.y < 0.998 && prevClip.w > 0.0) {
            vec4 history = texture2D(colortex4, prevUv);
            // Neighborhood clamping prevents ghosting on moving mobs/doors/fast turns
            vec3 pad = max((maxGi - minGi) * 0.35, vec3(0.04));
            history.rgb = clamp(history.rgb, max(vec3(0.0), minGi - pad), maxGi + pad);
            history.a = clamp(history.a, spatialGi.a - 0.15, spatialGi.a + 0.15);
            finalGi = mix(spatialGi, history, 0.78);
        }
    }

    vec3 albedo = texture2D(colortex5, texCoord).rgb;
    float ao = mix(0.45, 1.0, saturate(finalGi.a));
    // Softly balance GI chroma so colored bounces look realistic instead of squaring albedo saturation
    vec3 giNatural = mix(vec3(luminance(finalGi.rgb)), finalGi.rgb, 0.36);
    vec3 litOpaque = directLit * ao + albedo * giNatural * GI_INTENSITY;

    gl_FragData[0] = vec4(litOpaque, 1.0);
    gl_FragData[1] = finalGi;
    gl_FragData[2] = vec4(litOpaque, 1.0); // Save crisp opaque scene for composite water refraction & SSR
}
