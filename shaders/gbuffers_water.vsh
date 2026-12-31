#version 330 compatibility

#include "/lib/settings.glsl"

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform float frameTimeCounter;
uniform vec3 cameraPosition;

in vec3 mc_Entity;
in vec2 mc_midTexCoord;

out vec2 texCoord;
out vec2 midTexCoord;
out vec2 lmCoord;
out vec4 tintColor;
out vec3 worldNormal;
out vec3 worldPos;
out float blockId;

void main() {
    texCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    midTexCoord = mc_midTexCoord;
    lmCoord = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    tintColor = gl_Color;
    blockId = mc_Entity.x;

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vec3 playerPos = (gbufferModelViewInverse * viewPos).xyz;
    worldPos = playerPos + cameraPosition;

    #ifdef WATER_WAVES
    if (abs(blockId - 10001.0) < 0.5) {
        float wave = sin(worldPos.x * 1.8 + frameTimeCounter * 2.2) * cos(worldPos.z * 1.5 - frameTimeCounter * 1.7) * 0.032;
        playerPos.y += wave;
        viewPos = gbufferModelView * vec4(playerPos, 1.0);
    }
    #endif

    vec3 viewNormal = normalize(gl_NormalMatrix * gl_Normal);
    worldNormal = normalize(mat3(gbufferModelViewInverse) * viewNormal);

    gl_Position = gl_ProjectionMatrix * viewPos;
}
