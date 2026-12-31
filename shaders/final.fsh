#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform sampler2D colortex0;
uniform float viewWidth;
uniform float viewHeight;

in vec2 texCoord;

void main() {
    vec2 texel = vec2(1.0 / viewWidth, 1.0 / viewHeight);

    vec3 c = texture2D(colortex0, texCoord).rgb;
    vec3 n = texture2D(colortex0, texCoord + vec2(0.0, texel.y)).rgb;
    vec3 s = texture2D(colortex0, texCoord - vec2(0.0, texel.y)).rgb;
    vec3 e = texture2D(colortex0, texCoord + vec2(texel.x, 0.0)).rgb;
    vec3 w = texture2D(colortex0, texCoord - vec2(texel.x, 0.0)).rgb;

    // Subtle Contrast-Adaptive Sharpening (CAS) in HDR before tone mapping
    vec3 avg = (n + s + e + w) * 0.25;
    vec3 sharpened = max(c + (c - avg) * 0.18, vec3(0.0));

    // ACES Filmic Tone Mapping
    vec3 mapped = acesToneMap(sharpened * EXPOSURE_MULT);

    // Natural filmic color balance (adjustable via COLOR_SATURATION in Iris settings)
    float luma = luminance(mapped);
    mapped = mix(vec3(luma), mapped, COLOR_SATURATION);
    mapped = saturate(mapped);

    // Subtle cinematic edge vignette
    vec2 vigUv = texCoord * 2.0 - 1.0;
    float vignette = 1.0 - dot(vigUv, vigUv) * 0.08;
    mapped *= vignette;

    gl_FragColor = vec4(linearToSrgb(mapped), 1.0);
}
