#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform mat4 shadowModelView;
uniform mat4 shadowModelViewInverse;
uniform float frameTimeCounter;
uniform vec3 cameraPosition;

in vec3 mc_Entity;
in vec2 mc_midTexCoord;

out vec2 texCoord;
out vec2 midTexCoord;
out vec4 tintColor;
out vec3 worldNormal;
out float isWater;
out float isGlass;

void main() {
    texCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    midTexCoord = mc_midTexCoord;
    tintColor = gl_Color;
    isWater = (abs(mc_Entity.x - 10001.0) < 0.5) ? 1.0 : 0.0;
    isGlass = (abs(mc_Entity.x - 10008.0) < 0.5) ? 1.0 : 0.0;

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vec3 playerPos = (shadowModelViewInverse * viewPos).xyz;

    #ifdef WIND_ANIMATION
    if (abs(mc_Entity.x - 10002.0) < 0.5) {
        vec3 wp = playerPos + cameraPosition;
        float sway = sin(frameTimeCounter * 2.1 + wp.x * 1.4 + wp.z * 1.1 + wp.y * 0.6) * 0.045;
        playerPos.x += sway;
        playerPos.z += sway * 0.7;
        viewPos = shadowModelView * vec4(playerPos, 1.0);
    }
    #endif

    // Transform normal into world space for Reflective Shadow Map (RSM) GI
    vec3 shadowNormal = normalize(gl_NormalMatrix * gl_Normal);
    worldNormal = normalize(mat3(shadowModelViewInverse) * shadowNormal);

    vec4 clip = gl_ProjectionMatrix * viewPos;
    clip.xy = distortShadowPos(clip.xy);
    clip.z *= 0.5;
    gl_Position = clip;
}
