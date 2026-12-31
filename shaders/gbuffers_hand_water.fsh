#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/sky.glsl"

uniform sampler2D tex;
uniform vec4 entityColor;
uniform vec3 sunPosition;
uniform vec3 shadowLightPosition;
uniform mat4 gbufferModelViewInverse;
uniform float rainStrength;
uniform float nightVision;

in vec2 texCoord;
in vec2 lmCoord;
in vec4 tintColor;
in vec3 worldNormal;

/* DRAWBUFFERS:012 */
void main() {
    vec4 raw = texture2D(tex, texCoord) * tintColor;
    if (raw.a < 0.01) {
        discard;
    }

    raw.rgb = mix(raw.rgb, entityColor.rgb, entityColor.a);
    vec3 albedo = srgbToLinear(raw.rgb);
    vec3 n = normalize(worldNormal);

    float blockLight = clamp((lmCoord.x - 0.03125) / 0.9375, 0.0, 1.0);
    float skyLight = clamp((lmCoord.y - 0.03125) / 0.9375, 0.0, 1.0);

    vec3 sunWorldDir = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    vec3 lightWorldDir = normalize(mat3(gbufferModelViewInverse) * shadowLightPosition);

    // Match deferred.fsh lighting so modded weapons/items rendered on the translucent hand pass look 100% solid & consistent!
    vec3 sunCol = getSunColor(sunWorldDir.y, rainStrength);
    float ndotl = max(dot(n, lightWorldDir), 0.0);
    vec3 directSun = albedo * sunCol * ndotl * skyLight;

    float torchFalloff = pow(blockLight, 2.4) * 0.78 + pow(blockLight, 6.0) * 0.62;
    vec3 torchColor = mix(vec3(1.0, 0.62, 0.34), vec3(1.0, 0.86, 0.68), blockLight);
    vec3 blockLit = albedo * torchColor * torchFalloff;

    vec3 skyAmb = getAmbientSkyColor(sunWorldDir.y, rainStrength);
    float hemi = n.y * 0.35 + 0.65;
    vec3 caveFloor = vec3(0.004, 0.0045, 0.006) * (1.0 + nightVision * 40.0);
    vec3 ambient = albedo * (skyAmb * pow(skyLight, 1.45) * hemi + caveFloor);

    vec3 lit = directSun + blockLit + ambient;

    gl_FragData[0] = vec4(lit, raw.a);
    // Write hand mask (0.75) so composite.fsh NEVER applies glass/water reflections or distance fog to held weapons/items
    gl_FragData[1] = vec4(n * 0.5 + 0.5, 0.75);
    gl_FragData[2] = vec4(blockLight, skyLight, 0.30, 0.0);
}
