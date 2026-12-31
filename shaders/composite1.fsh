#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform sampler2D colortex0;
uniform float viewWidth;
uniform float viewHeight;

in vec2 texCoord;

vec3 extractBright(vec3 c) {
    float luma = luminance(c);
    // Only bloom true HDR light sources (torches, lava, glowstone, sun) — never sunlit blocks!
    float knee = smoothstep(1.85, 3.8, luma);
    return c * knee;
}

/* DRAWBUFFERS:6 */
void main() {
    #ifndef BLOOM_ENABLED
    gl_FragData[0] = vec4(0.0);
    return;
    #endif

    // Horizontal 9-tap separable Gaussian bloom pass
    float dx = 2.5 / viewWidth;
    const float w[5] = float[5](0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216);

    vec3 sum = extractBright(texture2D(colortex0, texCoord).rgb) * w[0];
    for (int i = 1; i < 5; i++) {
        vec2 off = vec2(dx * float(i), 0.0);
        sum += extractBright(texture2D(colortex0, clamp(texCoord + off, vec2(0.001), vec2(0.999))).rgb) * w[i];
        sum += extractBright(texture2D(colortex0, clamp(texCoord - off, vec2(0.001), vec2(0.999))).rgb) * w[i];
    }

    gl_FragData[0] = vec4(min(sum, vec3(8.0)), 1.0);
}
