#version 330 compatibility

#include "/lib/common.glsl"

uniform sampler2D tex;
uniform float alphaTestRef;
uniform vec3 sunPosition;
uniform mat4 gbufferModelViewInverse;
uniform float rainStrength;

in vec2 texCoord;
in vec2 lmCoord;
in vec4 tintColor;

/* DRAWBUFFERS:012 */
void main() {
    vec4 col = texture2D(tex, texCoord) * tintColor;
    if (col.a < max(alphaTestRef, 0.05)) {
        discard;
    }

    float blockLight = clamp((lmCoord.x - 0.03125) / 0.9375, 0.0, 1.0);
    float skyLight = clamp((lmCoord.y - 0.03125) / 0.9375, 0.0, 1.0);

    gl_FragData[0] = vec4(col.rgb, col.a);
    gl_FragData[1] = vec4(0.5, 1.0, 0.5, 0.50);
    gl_FragData[2] = vec4(blockLight, skyLight, 0.05, 0.0);
}
