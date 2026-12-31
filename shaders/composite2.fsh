#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex6;
uniform float viewWidth;
uniform float viewHeight;

in vec2 texCoord;

/* DRAWBUFFERS:0 */
void main() {
    vec3 scene = texture2D(colortex0, texCoord).rgb;

    #ifdef BLOOM_ENABLED
    // Vertical 9-tap separable Gaussian bloom pass + combine
    float dy = 2.5 / viewHeight;
    const float w[5] = float[5](0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216);

    vec3 bloom = texture2D(colortex6, texCoord).rgb * w[0];
    for (int i = 1; i < 5; i++) {
        vec2 off = vec2(0.0, dy * float(i));
        bloom += texture2D(colortex6, clamp(texCoord + off, vec2(0.001), vec2(0.999))).rgb * w[i];
        bloom += texture2D(colortex6, clamp(texCoord - off, vec2(0.001), vec2(0.999))).rgb * w[i];
    }

    scene += bloom * 0.20;
    #endif

    gl_FragData[0] = vec4(scene, 1.0);
}
