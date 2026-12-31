#version 330 compatibility

/* DRAWBUFFERS:01 */
void main() {
    // Discard vanilla flat sun/moon quads so our physical atmospheric sky & sun/moon disk render cleanly
    discard;
}
