#version 330 compatibility

#include "/lib/common.glsl"

uniform sampler2D tex;
uniform vec3 sunPosition;
uniform mat4 gbufferModelViewInverse;

in vec2 texCoord;
in vec2 lmCoord;
in vec4 tintColor;

/* DRAWBUFFERS:0 */
void main() {
    vec4 col = texture2D(tex, texCoord) * tintColor;
    if (col.a < 0.05) {
        discard;
    }

    vec3 sunWorld = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    float day = smoothstep(-0.1, 0.25, sunWorld.y);
    vec3 weatherCol = srgbToLinear(col.rgb) * mix(vec3(0.08, 0.11, 0.18), vec3(0.45, 0.52, 0.62), day);

    gl_FragData[0] = vec4(weatherCol, col.a * 0.55);
}
