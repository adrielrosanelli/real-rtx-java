#version 330 compatibility

out vec2 texCoord;
out vec4 tintColor;

void main() {
    texCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    tintColor = gl_Color;
    gl_Position = ftransform();
}
