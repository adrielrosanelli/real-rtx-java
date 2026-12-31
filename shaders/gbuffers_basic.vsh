#version 330 compatibility

out vec4 tintColor;

void main() {
    tintColor = gl_Color;
    gl_Position = ftransform();
}
