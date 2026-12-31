#version 330 compatibility

#include "/lib/settings.glsl"

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform float frameTimeCounter;
uniform vec3 cameraPosition;

in vec3 mc_Entity;

out vec2 texCoord;
out vec2 lmCoord;
out vec4 tintColor;
out vec3 worldNormal;
out vec3 worldPos;
out float blockId;

void main() {
    texCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmCoord = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    tintColor = gl_Color;
    blockId = mc_Entity.x;

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vec3 playerPos = (gbufferModelViewInverse * viewPos).xyz;
    worldPos = playerPos + cameraPosition;

    #ifdef WIND_ANIMATION
    if (abs(blockId - 10002.0) < 0.5) {
        float w = sin(frameTimeCounter * 2.1 + worldPos.x * 1.4 + worldPos.z * 1.1 + worldPos.y * 0.6);
        float w2 = cos(frameTimeCounter * 1.6 + worldPos.z * 1.7 - worldPos.x * 0.8);
        playerPos.x += w * 0.045;
        playerPos.z += w2 * 0.035;
        viewPos = gbufferModelView * vec4(playerPos, 1.0);
    }
    #endif

    vec3 viewNormal = normalize(gl_NormalMatrix * gl_Normal);
    worldNormal = normalize(mat3(gbufferModelViewInverse) * viewNormal);

    gl_Position = gl_ProjectionMatrix * viewPos;
}
