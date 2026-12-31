// Shared math, space transforms, shadow distortion, hashing, and tone mapping

const float PI = 3.14159265359;
const float SHADOW_DISTORT_FACTOR = 0.82;

float saturate(float x) {
    return clamp(x, 0.0, 1.0);
}

vec3 saturate(vec3 x) {
    return clamp(x, 0.0, 1.0);
}

vec3 srgbToLinear(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(2.2));
}

vec3 linearToSrgb(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2));
}

float luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Shadow map distortion (allocates much higher shadow texel density near the player)
vec2 distortShadowPos(vec2 pos) {
    float dist = length(pos);
    float factor = mix(1.0, dist, SHADOW_DISTORT_FACTOR);
    return pos / max(factor, 0.0001);
}

float getShadowDistortBias(vec2 pos) {
    float dist = length(pos);
    return mix(1.0, dist, SHADOW_DISTORT_FACTOR);
}

// Fast spatiotemporal Interleaved Gradient Noise (minimizes visible dithering)
float interleavedGradientNoise(vec2 pixelCoord, int frameCounter) {
    vec2 p = pixelCoord + float(frameCounter & 63) * vec2(5.588238, 5.588238);
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

float valueNoise2D(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash12(i);
    float b = hash12(i + vec2(1.0, 0.0));
    float c = hash12(i + vec2(0.0, 1.0));
    float d = hash12(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2D(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
    for (int i = 0; i < 4; i++) {
        v += a * valueNoise2D(p);
        p = rot * p * 2.03 + vec2(17.1, 31.7);
        a *= 0.5;
    }
    return v;
}

// Reconstruct View Position from screen UV + depth buffer value
vec3 screenToViewPos(vec2 uv, float depth, mat4 invProj) {
    vec4 clip = vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
    vec4 view = invProj * clip;
    return view.xyz / view.w;
}

vec3 viewToScreenPos(vec3 viewPos, mat4 proj) {
    vec4 clip = proj * vec4(viewPos, 1.0);
    return (clip.xyz / clip.w) * 0.5 + 0.5;
}

vec3 viewToPlayerPos(vec3 viewPos, mat4 invModelView) {
    return (invModelView * vec4(viewPos, 1.0)).xyz;
}

vec3 playerToShadowClip(vec3 playerPos, mat4 shadowMV, mat4 shadowProj) {
    vec4 sp = shadowProj * (shadowMV * vec4(playerPos, 1.0));
    vec3 ndc = sp.xyz / sp.w;
    ndc.xy = distortShadowPos(ndc.xy);
    ndc.z *= 0.5;
    return ndc * 0.5 + 0.5;
}

vec3 fresnelSchlick(float cosTheta, vec3 f0) {
    return f0 + (1.0 - f0) * pow(clamp(1.0 - cosTheta, 0.0, 1.0), 5.0);
}

float fresnelSchlickScalar(float cosTheta, float f0) {
    return f0 + (1.0 - f0) * pow(clamp(1.0 - cosTheta, 0.0, 1.0), 5.0);
}

void buildBasis(vec3 n, out vec3 t, out vec3 b) {
    vec3 up = abs(n.y) < 0.995 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    t = normalize(cross(up, n));
    b = cross(n, t);
}

// Filmic ACES fitted curve (crisp contrast, rich colors without blowing out highlights)
vec3 acesToneMap(vec3 x) {
    const float a = 2.51;
    const float b = 0.03;
    const float c = 2.43;
    const float d = 0.59;
    const float e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}
