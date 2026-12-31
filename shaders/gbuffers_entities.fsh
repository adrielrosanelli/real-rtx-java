#version 330 compatibility

uniform sampler2D tex;
uniform vec4 entityColor;
uniform float alphaTestRef;

in vec2 texCoord;
in vec2 lmCoord;
in vec4 tintColor;
in vec3 worldNormal;

/* DRAWBUFFERS:012 */
void main() {
    vec4 albedo = texture2D(tex, texCoord) * tintColor;
    if (albedo.a < max(alphaTestRef, 0.08)) {
        discard;
    }

    // Apply Minecraft damage red flash / creeper white flash
    albedo.rgb = mix(albedo.rgb, entityColor.rgb, entityColor.a);

    float blockLight = clamp((lmCoord.x - 0.03125) / 0.9375, 0.0, 1.0);
    float skyLight = clamp((lmCoord.y - 0.03125) / 0.9375, 0.0, 1.0);

    gl_FragData[0] = vec4(albedo.rgb, 1.0);
    gl_FragData[1] = vec4(normalize(worldNormal) * 0.5 + 0.5, 0.50);
    gl_FragData[2] = vec4(blockLight, skyLight, 0.16, 0.0);
}
