#version 330 compatibility

in vec4 tintColor;

/* DRAWBUFFERS:0 */
void main() {
    gl_FragData[0] = tintColor;
}
