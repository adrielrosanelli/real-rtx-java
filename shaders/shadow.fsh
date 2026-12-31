#version 330 compatibility

uniform sampler2D tex;
uniform float alphaTestRef;

in vec2 texCoord;
in vec2 midTexCoord;
in vec4 tintColor;
in vec3 worldNormal;
in float isWater;
in float isGlass;

/* DRAWBUFFERS:01 */
void main() {
    vec4 albedo = texture2D(tex, texCoord) * tintColor;

    if (isGlass > 0.5) {
        vec4 centerSample = texture2D(tex, midTexCoord) * tintColor;
        if (centerSample.a < 0.08) {
            // Clear glass lets sunlight pass cleanly without border shadow lines
            discard;
        }
        // Stained glass casts smooth colored shadows without grid dividers
        gl_FragData[0] = vec4(centerSample.rgb, clamp(centerSample.a * 0.75, 0.2, 0.85));
        gl_FragData[1] = vec4(normalize(worldNormal) * 0.5 + 0.5, 1.0);
        return;
    }

    if (albedo.a < max(alphaTestRef, 0.1) && isWater < 0.5) {
        discard;
    }

    if (isWater > 0.5) {
        // Subtle blue tint for water caustics / underwater light transmission
        albedo = vec4(0.45, 0.80, 0.95, 0.35);
    }

    gl_FragData[0] = albedo;
    gl_FragData[1] = vec4(normalize(worldNormal) * 0.5 + 0.5, 1.0);
}
