#version 330 compatibility

#include "/lib/common.glsl"

uniform sampler2D tex;

in vec2 texCoord;
in vec4 tintColor;

/* DRAWBUFFERS:0 */
void main() {
    vec4 col = texture2D(tex, texCoord) * tintColor;
    if (col.a < 0.05) {
        discard;
    }
    gl_FragData[0] = vec4(srgbToLinear(col.rgb) * 3.8, col.a);
}
