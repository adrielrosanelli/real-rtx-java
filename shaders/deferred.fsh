#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/sky.glsl"
#include "/lib/raytrace.glsl"

/*
const int colortex0Format = RGBA16F;
const int colortex1Format = RGBA16F;
const int colortex2Format = RGBA16F;
const int colortex3Format = RGBA16F;
const int colortex4Format = RGBA16F;
const int colortex5Format = RGBA16F;
const int colortex6Format = RGBA16F;
const int shadowcolor0Format = RGBA8;
const int shadowcolor1Format = RGBA8;
const bool colortex4Clear = false;
*/

uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex2;
uniform sampler2D depthtex0;
uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;
uniform sampler2D shadowcolor0;
uniform sampler2D shadowcolor1;

uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;
uniform mat4 shadowModelViewInverse;
uniform mat4 shadowProjectionInverse;

uniform vec3 sunPosition;
uniform vec3 shadowLightPosition;
uniform vec3 cameraPosition;
uniform vec3 fogColor;
uniform float viewWidth;
uniform float viewHeight;
uniform float rainStrength;
uniform float frameTimeCounter;
uniform float nightVision;
uniform float blindness;
uniform float darknessFactor;
uniform int frameCounter;
uniform int heldBlockLightValue;
uniform int heldBlockLightValue2;

in vec2 texCoord;

// Fast 3D Screen-Space Ray-Traced GI + Contact AO + Emissive Bounce
vec4 computeScreenSpaceRTGI(
    vec3 viewPos,
    vec3 viewNormal,
    float noiseVal,
    vec3 sunWorldDir,
    vec3 sunCol
) {
    #if RT_GI_QUALITY == 1
    const int NUM_RAYS = 3;
    const int STEPS = 6;
    #elif RT_GI_QUALITY == 2
    const int NUM_RAYS = 4;
    const int STEPS = 8;
    #else
    const int NUM_RAYS = 6;
    const int STEPS = 10;
    #endif

    vec3 t, b;
    buildBasis(viewNormal, t, b);

    vec3 giAccum = vec3(0.0);
    float occAccum = 0.0;
    float baseDist = max(0.35, length(viewPos) * 0.035);

    for (int r = 0; r < NUM_RAYS; r++) {
        vec2 rnd = hash22(gl_FragCoord.xy + vec2(float(r) * 37.3, float(frameCounter & 63) * 17.1));
        float phi = 2.0 * PI * fract(rnd.x + noiseVal);
        float cosTheta = sqrt(max(0.05, 1.0 - rnd.y));
        float sinTheta = sqrt(max(0.0, 1.0 - cosTheta * cosTheta));

        vec3 rayDir = normalize(t * (cos(phi) * sinTheta) + b * (sin(phi) * sinTheta) + viewNormal * cosTheta);
        float stepLen = baseDist * (0.5 + 0.5 * rnd.y);
        vec3 rayPos = viewPos + viewNormal * 0.08 + rayDir * stepLen;

        bool hit = false;
        for (int s = 0; s < STEPS; s++) {
            vec3 sp = viewToScreenPos(rayPos, gbufferProjection);
            if (sp.x <= 0.002 || sp.x >= 0.998 || sp.y <= 0.002 || sp.y >= 0.998) {
                break;
            }
            float sd = texture2D(depthtex0, sp.xy).r;
            if (sd < 0.9999) {
                vec3 sv = screenToViewPos(sp.xy, sd, gbufferProjectionInverse);
                float diff = sv.z - rayPos.z;
                if (diff > 0.02 && diff < max(1.6, stepLen * 2.8)) {
                    hit = true;
                    float hitDist = length(sv - viewPos);
                    occAccum += exp(-hitDist * 0.35);

                    // Sample hit surface albedo & material for local colored + emissive bounce!
                    vec3 hitAlbedo = srgbToLinear(texture2D(colortex0, sp.xy).rgb);
                    vec4 hitMat = texture2D(colortex2, sp.xy);
                    float hitBlockLight = hitMat.r;
                    float hitSkyLight = hitMat.g;
                    float hitMatId = hitMat.a;

                    vec3 hitEmission = vec3(0.0);
                    if (hitMatId > 0.48 && hitMatId < 0.56) {
                        hitEmission = hitAlbedo * vec3(4.5, 2.8, 1.2);
                    } else if (hitMatId >= 0.57 && hitMatId < 0.63) {
                        // Procedural lava casts rich fiery orange bounce onto nearby cave walls!
                        float lavaHeat = hitMat.b;
                        hitEmission = hitAlbedo * mix(1.4, 5.2, lavaHeat) * vec3(1.15, 0.72, 0.32);
                    } else if (hitMatId >= 0.65 && hitMatId < 0.76) {
                        hitEmission = hitAlbedo * vec3(1.5, 3.8, 4.5);
                    } else if (hitMatId >= 0.78 && hitMatId < 0.90) {
                        hitEmission = hitAlbedo * vec3(3.4, 1.2, 3.8);
                    }

                    vec3 hitLit = hitAlbedo * (
                        sunCol * hitSkyLight * 0.38
                        + vec3(1.0, 0.58, 0.24) * pow(hitBlockLight, 2.2) * 1.6
                    ) + hitEmission;

                    giAccum += hitLit / (1.0 + hitDist * hitDist * 0.14);
                    break;
                }
            }
            stepLen *= 1.38;
            rayPos += rayDir * stepLen;
        }
    }

    float ao = saturate(1.0 - (occAccum / float(NUM_RAYS)) * 0.85);
    vec3 gi = (giAccum / float(NUM_RAYS)) * 1.15;
    return vec4(gi, ao);
}

/* DRAWBUFFERS:035 */
void main() {
    float depth = texture2D(depthtex0, texCoord).r;
    vec4 rawAlbedo = texture2D(colortex0, texCoord);
    vec4 normalData = texture2D(colortex1, texCoord);
    vec4 matData = texture2D(colortex2, texCoord);

    vec3 viewPos = screenToViewPos(texCoord, depth, gbufferProjectionInverse);
    vec3 playerPos = viewToPlayerPos(viewPos, gbufferModelViewInverse);
    vec3 viewDirWorld = normalize(playerPos);

    vec3 sunWorldDir = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    vec3 lightWorldDir = normalize(mat3(gbufferModelViewInverse) * shadowLightPosition);

    // Sky pixels
    if (depth >= 0.9999 || normalData.a < 0.05) {
        vec3 sky = evaluateSky(viewDirWorld, sunWorldDir, rainStrength, frameTimeCounter, true, true);
        gl_FragData[0] = vec4(sky, 1.0);
        gl_FragData[1] = vec4(0.0, 0.0, 0.0, 1.0);
        gl_FragData[2] = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }

    vec3 albedo = srgbToLinear(rawAlbedo.rgb);
    vec3 worldNormal = normalize(normalData.rgb * 2.0 - 1.0);
    vec3 viewNormal = normalize(mat3(gbufferModelView) * worldNormal);
    float mask = normalData.a;
    bool isHand = (mask > 0.65 && mask < 0.85);

    float blockLight = matData.r;
    float skyLight = matData.g;
    float smoothness = matData.b;
    float matId = matData.a;

    float roughness = clamp(1.0 - smoothness, 0.04, 0.98);
    bool isFoliage = (matId > 0.10 && matId < 0.22);
    bool isMetallic = (matId > 0.28 && matId < 0.39);
    bool isOreGem = (matId >= 0.39 && matId < 0.46);
    bool isWarmEmissive = (matId > 0.48 && matId < 0.56);
    bool isLava = (matId >= 0.57 && matId < 0.63);
    bool isCoolEmissive = (matId >= 0.65 && matId < 0.76);
    bool isPurpleEmissive = (matId >= 0.78 && matId < 0.90);

    float noiseVal = interleavedGradientNoise(gl_FragCoord.xy, frameCounter);

    // 1. Direct Sun / Moon lighting with PCSS Soft Shadows
    vec3 sunCol = getSunColor(sunWorldDir.y, rainStrength);
    vec3 shadow = vec3(1.0);
    if (!isHand) {
        shadow = computePcssShadow(
            playerPos, worldNormal, lightWorldDir, noiseVal,
            shadowtex0, shadowtex1, shadowcolor0,
            shadowModelView, shadowProjection
        );
    }

    float ndotl = max(dot(worldNormal, lightWorldDir), 0.0);
    vec3 viewToCam = normalize(-playerPos);
    vec3 halfVec = normalize(lightWorldDir + viewToCam);
    float ndoth = max(dot(worldNormal, halfVec), 0.0);
    float vdoth = max(dot(viewToCam, halfVec), 0.0);

    float metallic = (isMetallic || isOreGem) ? 0.80 : 0.0;
    vec3 f0 = mix(vec3(0.04), albedo, metallic);
    vec3 F = fresnelSchlick(vdoth, f0);
    vec3 kD = (vec3(1.0) - F) * (1.0 - metallic);

    // GGX direct specular highlight
    float a = roughness * roughness;
    float a2 = max(a * a, 0.0008);
    float denom = ndoth * ndoth * (a2 - 1.0) + 1.0;
    float D = a2 / max(PI * denom * denom, 0.0001);
    vec3 specular = (D * F) * 0.22 * ndotl;

    // Foliage backlit Subsurface Scattering (natural sun glow through leaves & grass)
    vec3 sss = vec3(0.0);
    if (isFoliage) {
        float backLight = pow(saturate(dot(-viewToCam, lightWorldDir)), 3.0) * 0.50 + 0.18;
        sss = albedo * sunCol * backLight * shadow * 0.36;
        ndotl = max(ndotl, 0.32);
    }

    vec3 directSun = (kD * albedo * ndotl + specular) * sunCol * shadow + sss;

    // 2. Physical Torch / Block Light + Dynamic Held-Torch Hand Light (supports OffhandTorch!)
    float torchFalloff = pow(blockLight, 2.4) * 0.78 + pow(blockLight, 6.0) * 0.62;
    vec3 torchColor = mix(vec3(1.0, 0.62, 0.34), vec3(1.0, 0.86, 0.68), blockLight);

    // Dynamic hand torchlight
    float heldVal = float(max(heldBlockLightValue, heldBlockLightValue2)) / 15.0;
    vec3 heldLight = vec3(0.0);
    if (heldVal > 0.01 && !isHand) {
        float dist = length(playerPos);
        float atten = saturate(1.0 - dist / (11.5 * heldVal));
        atten = atten * atten;
        float facing = max(dot(worldNormal, normalize(-playerPos)), 0.18);
        heldLight = albedo * vec3(1.0, 0.74, 0.46) * atten * heldVal * facing * 0.72;
    }

    vec3 blockLighting = albedo * torchColor * torchFalloff + heldLight;

    // 3. Base Sky Hemisphere Ambient + Realistic Dark Cave Floor + Night Vision
    vec3 skyAmb = getAmbientSkyColor(sunWorldDir.y, rainStrength);
    float hemi = worldNormal.y * 0.35 + 0.65;
    vec3 caveFloor = vec3(0.0018, 0.0022, 0.0032) * (1.0 + nightVision * 55.0);
    vec3 ambient = albedo * (skyAmb * pow(skyLight, 1.55) * hemi + caveFloor);

    // 4. HDR Self-Emission for light-emitting blocks, procedural lava & subtle crystalline ore gleam
    vec3 emission = vec3(0.0);
    if (isOreGem) {
        // Subtle gem shimmer on protruding ore crystals so they glint naturally in caves
        emission = albedo * 0.26;
    } else if (isWarmEmissive) {
        emission = albedo * vec3(3.2, 2.0, 0.95);
    } else if (isLava) {
        // Temperature-driven HDR lava radiance: dark viscous eddies stay rich, hot golden cores glow & bloom!
        float heat = smoothness;
        float glowMult = mix(0.75, 4.1, heat * heat);
        emission = albedo * glowMult;
    } else if (isCoolEmissive) {
        emission = albedo * vec3(1.1, 2.8, 3.4);
    } else if (isPurpleEmissive) {
        emission = albedo * vec3(2.5, 0.9, 2.8);
    }

    // 5. Real Ray-Traced Global Illumination: World-Space RSM Sun Bounce + 3D Screen-Space RT GI
    vec3 rsmGi = vec3(0.0);
    vec4 ssrt = vec4(0.0, 0.0, 0.0, 1.0);
    if (!isHand) {
        rsmGi = computeRsmBounceGI(
            playerPos, worldNormal, lightWorldDir, sunCol, noiseVal,
            shadowtex1, shadowcolor0, shadowcolor1,
            shadowModelView, shadowProjection, shadowModelViewInverse, shadowProjectionInverse
        );
        ssrt = computeScreenSpaceRTGI(viewPos, viewNormal, noiseVal, lightWorldDir, sunCol);
    }

    vec3 totalGi = isLava ? vec3(0.0) : (rsmGi + ssrt.rgb) * (1.0 - metallic * 0.7);
    vec3 directLit = isLava ? emission : (directSun + blockLighting + ambient + emission);
    float finalAo = isLava ? 1.0 : ssrt.a;

    // Blindness / Warden darkness fade
    float darkMask = saturate(1.0 - max(blindness, darknessFactor) * 0.88);
    directLit *= darkMask;

    gl_FragData[0] = vec4(directLit, 1.0);
    gl_FragData[1] = vec4(totalGi, finalAo);
    gl_FragData[2] = vec4(albedo, 1.0);
}
