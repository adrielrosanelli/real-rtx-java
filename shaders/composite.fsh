#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/sky.glsl"
#include "/lib/raytrace.glsl"

uniform sampler2D colortex0; // Current HDR scene (opaque + alpha-blended translucent)
uniform sampler2D colortex1; // World normal + mask
uniform sampler2D colortex2; // Lightmap + smoothness + matId
uniform sampler2D colortex3; // Water/translucent raw albedo
uniform sampler2D colortex5; // Clean lit opaque scene behind water
uniform sampler2D depthtex0; // Front depth (including water)
uniform sampler2D depthtex1; // Opaque depth (behind water)
uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;

uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;

uniform vec3 sunPosition;
uniform vec3 shadowLightPosition;
uniform vec3 cameraPosition;
uniform float far;
uniform float rainStrength;
uniform float frameTimeCounter;
uniform int frameCounter;
uniform int isEyeInWater;

in vec2 texCoord;

float computeCaustics(vec2 xz, float t) {
    vec2 p1 = xz * 1.15 + vec2(t * 0.35, -t * 0.28);
    vec2 p2 = xz * 1.45 - vec2(t * 0.25, t * 0.38);
    float v1 = sin(p1.x * 2.1 + sin(p1.y * 1.7)) * cos(p1.y * 1.9 - cos(p1.x * 1.5));
    float v2 = sin(p2.x * 2.5 - cos(p2.y * 2.2)) * cos(p2.y * 2.3 + sin(p2.x * 1.8));
    float c = abs(v1 + v2);
    return pow(saturate(1.0 - c * 0.72), 4.0);
}

/* DRAWBUFFERS:0 */
void main() {
    float depth0 = texture2D(depthtex0, texCoord).r;
    float depth1 = texture2D(depthtex1, texCoord).r;

    vec3 color = texture2D(colortex0, texCoord).rgb;
    vec4 normalData = texture2D(colortex1, texCoord);
    vec4 matData = texture2D(colortex2, texCoord);

    vec3 viewPos0 = screenToViewPos(texCoord, depth0, gbufferProjectionInverse);
    vec3 playerPos0 = viewToPlayerPos(viewPos0, gbufferModelViewInverse);
    vec3 viewDirWorld = normalize(playerPos0);
    float dist0 = length(viewPos0);

    vec3 sunWorldDir = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    vec3 lightWorldDir = normalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
    vec3 sunCol = getSunColor(sunWorldDir.y, rainStrength);
    float day = smoothstep(-0.10, 0.25, sunWorldDir.y);

    float noiseVal = interleavedGradientNoise(gl_FragCoord.xy, frameCounter);

    float mask = normalData.a;
    bool isSky = (depth0 >= 0.9999 || mask < 0.05);
    bool isHand = (mask > 0.65 && mask < 0.85);
    bool isTranslucent = (depth0 < depth1 - 0.00001) && (mask > 0.90);

    float skyLight = matData.g;
    float smoothness = matData.b;
    float matId = matData.a;

    if (!isSky && !isHand) {
        vec3 worldNormal = normalize(normalData.rgb * 2.0 - 1.0);
        vec3 viewNormal = normalize(mat3(gbufferModelView) * worldNormal);
        vec3 viewDir = normalize(viewPos0);
        vec3 worldPos = playerPos0 + cameraPosition;

        if (isTranslucent && matId > 0.96) {
            // === WATER: Refraction + Beer-Lambert Absorption + Caustics + 3D RT Reflections ===
            vec3 viewPos1 = screenToViewPos(texCoord, depth1, gbufferProjectionInverse);
            vec3 playerPos1 = viewToPlayerPos(viewPos1, gbufferModelViewInverse);
            float waterThickness = max(0.05, length(viewPos1) - dist0);

            // Screen-space refraction with leak guard
            vec2 refrOffset = worldNormal.xz * (0.018 / max(1.0, dist0 * 0.22));
            vec2 refrUv = clamp(texCoord + refrOffset, vec2(0.002), vec2(0.998));
            float refrD0 = texture2D(depthtex0, refrUv).r;
            float refrD1 = texture2D(depthtex1, refrUv).r;
            if (refrD0 >= refrD1 - 0.00001) {
                refrUv = texCoord;
            }

            vec3 underwater = texture2D(colortex5, refrUv).rgb;

            // Animated underwater sun caustics on riverbed
            #ifdef WATER_WAVES
            if (sunWorldDir.y > 0.02 && rainStrength < 0.85) {
                vec3 bedWorldPos = playerPos1 + cameraPosition;
                float caust = computeCaustics(bedWorldPos.xz + bedWorldPos.y * 0.35, frameTimeCounter);
                float caustFade = exp(-waterThickness * 0.16) * skyLight * (1.0 - rainStrength * 0.8);
                underwater += underwater * sunCol * caust * caustFade * 0.85;
            }
            #endif

            // Beer-Lambert depth absorption + deep ocean scattering
            vec3 absorb = exp(-waterThickness * vec3(0.36, 0.13, 0.08));
            vec3 deepScatter = mix(vec3(0.005, 0.016, 0.028), vec3(0.018, 0.095, 0.145), day) * max(skyLight, 0.15);
            vec3 refracted = mix(deepScatter, underwater, absorb);

            // 3D Ray-Marched Reflection + Physical Sky Fallback
            vec3 reflView = reflect(viewDir, viewNormal);
            vec3 reflWorld = normalize(mat3(gbufferModelViewInverse) * reflView);
            vec3 skyRefl = evaluateSky(reflWorld, sunWorldDir, rainStrength, frameTimeCounter, false, true) * max(skyLight, 0.12);
            vec4 ssr = traceScreenSpaceReflection(
                viewPos0, reflView, 0.04, noiseVal,
                depthtex1, colortex5, gbufferProjection, gbufferProjectionInverse
            );
            vec3 reflection = mix(skyRefl, ssr.rgb, ssr.a);

            // Fresnel blend
            float cosTheta = max(dot(-viewDirWorld, worldNormal), 0.0);
            float fresnel = fresnelSchlickScalar(cosTheta, 0.028);
            color = mix(refracted, reflection, saturate(fresnel * 1.05));

            // Crisp GGX Sun/Moon specular sparkle on wave crests
            vec3 halfVec = normalize(lightWorldDir - viewDirWorld);
            float ndoth = max(dot(worldNormal, halfVec), 0.0);
            float sparkle = pow(ndoth, 280.0) * 6.5 + pow(ndoth, 42.0) * 0.25;
            color += sunCol * sparkle * skyLight * (1.0 - rainStrength * 0.85);

        } else if (isTranslucent && matId > 0.91 && matId <= 0.94) {
            // === SEAMLESS GLASS (Clear, Stained, Tinted, Panes): Crisp Transmission + 3D RT Reflection ===
            vec4 glassData = texture2D(colortex3, texCoord);
            vec3 glassTint = srgbToLinear(glassData.rgb);
            float glassAlpha = glassData.a;

            // Read colortex0 (includes any water, portals, or stained glass behind this glass pane -> no water X-ray!)
            vec3 behind = texture2D(colortex0, texCoord).rgb;
            vec3 transmitted = mix(behind, behind * mix(vec3(1.0), glassTint, 0.72) + glassTint * 0.04, glassAlpha);

            // Physical Fresnel 3D Ray-Traced Reflection
            vec3 reflView = reflect(viewDir, viewNormal);
            vec3 reflWorld = normalize(mat3(gbufferModelViewInverse) * reflView);
            vec3 skyRefl = evaluateSky(reflWorld, sunWorldDir, rainStrength, frameTimeCounter, false, true) * max(skyLight, 0.15);
            vec4 ssr = traceScreenSpaceReflection(
                viewPos0, reflView, 0.03, noiseVal,
                depthtex1, colortex5, gbufferProjection, gbufferProjectionInverse
            );
            vec3 reflection = mix(skyRefl, ssr.rgb, ssr.a);

            float cosTheta = max(dot(-viewDirWorld, worldNormal), 0.0);
            float fresnel = fresnelSchlickScalar(cosTheta, 0.055);
            color = mix(transmitted, reflection, saturate(fresnel * 0.92));

            // Crisp sun/moon glint on glass pane
            vec3 halfVec = normalize(lightWorldDir - viewDirWorld);
            float ndoth = max(dot(worldNormal, halfVec), 0.0);
            color += sunCol * pow(ndoth, 320.0) * 3.5 * skyLight * (1.0 - rainStrength * 0.85);

        } else if (isTranslucent && matId > 0.94) {
            // === ICE & OTHER TRANSLUCENT: Clean Fresnel 3D Ray-Traced Reflection ===
            vec3 reflView = reflect(viewDir, viewNormal);
            vec3 reflWorld = normalize(mat3(gbufferModelViewInverse) * reflView);
            vec3 skyRefl = evaluateSky(reflWorld, sunWorldDir, rainStrength, frameTimeCounter, false, true) * max(skyLight, 0.15);
            vec4 ssr = traceScreenSpaceReflection(
                viewPos0, reflView, 0.06, noiseVal,
                depthtex1, colortex5, gbufferProjection, gbufferProjectionInverse
            );
            vec3 reflection = mix(skyRefl, ssr.rgb, ssr.a);
            float cosTheta = max(dot(-viewDirWorld, worldNormal), 0.0);
            float fresnel = fresnelSchlickScalar(cosTheta, 0.05);
            color = mix(color, reflection, fresnel * 0.78);

        } else {
            // === OPAQUE METALS, GEMS & DYNAMIC RAIN PUDDLES ===
            float wetSmooth = smoothness;
            float reflStrength = 0.0;
            bool isMetallic = (matId > 0.28 && matId < 0.45);

            if (isMetallic) {
                reflStrength = saturate(smoothness * 0.62);
            }

            #ifdef RAIN_PUDDLES
            if (rainStrength > 0.01 && worldNormal.y > 0.78 && skyLight > 0.72) {
                float puddleNoise = fbm2D(worldPos.xz * 0.38);
                float puddle = smoothstep(0.44, 0.62, puddleNoise) * rainStrength;
                wetSmooth = max(wetSmooth, mix(0.25, 0.94, puddle));
                reflStrength = max(reflStrength, puddle * 0.78);
            }
            #endif

            if (reflStrength > 0.08 && dist0 < 96.0) {
                vec3 reflView = reflect(viewDir, viewNormal);
                vec3 reflWorld = normalize(mat3(gbufferModelViewInverse) * reflView);
                vec3 skyRefl = evaluateSky(reflWorld, sunWorldDir, rainStrength, frameTimeCounter, false, true) * pow(skyLight, 1.8);
                vec4 ssr = traceScreenSpaceReflection(
                    viewPos0, reflView, 1.0 - wetSmooth, noiseVal,
                    depthtex1, colortex5, gbufferProjection, gbufferProjectionInverse
                );
                vec3 reflection = mix(skyRefl, ssr.rgb, ssr.a);

                float cosTheta = max(dot(-viewDirWorld, worldNormal), 0.0);
                float f0 = isMetallic ? 0.24 : 0.04;
                float fresnel = fresnelSchlickScalar(cosTheta, f0);
                // Keep dark metals grounded so they never look like see-through sky windows
                if (isMetallic) {
                    float baseLuma = clamp(luminance(color) * 2.2 + 0.18, 0.18, 1.0);
                    reflection *= mix(vec3(baseLuma), normalize(color + vec3(0.05)) * baseLuma * 1.35, 0.45);
                }
                color = mix(color, reflection, saturate(fresnel * reflStrength));
            }
        }
    }

    // === UNDERWATER CAUSTICS ON ALL SUBMERGED SURFACES ===
    if (isEyeInWater == 1 && !isSky && !isHand) {
        vec3 uwWorldPos = playerPos0 + cameraPosition;
        vec3 uwNormal = normalize(normalData.rgb * 2.0 - 1.0);
        float uwUp = saturate(uwNormal.y * 0.7 + 0.35);

        #ifdef WATER_WAVES
        if (sunWorldDir.y > -0.02 && rainStrength < 0.90) {
            // Sample shadowtex1 (opaque-only) so sunlight passes through the water surface above you,
            // while overhangs, bridges, and caves still block underwater caustics realistically!
            vec3 sc = playerToShadowClip(playerPos0 + uwNormal * 0.08, shadowModelView, shadowProjection);
            float lit = 1.0;
            if (sc.x > 0.002 && sc.x < 0.998 && sc.y > 0.002 && sc.y < 0.998 && sc.z < 1.0) {
                lit = step(sc.z - 0.0008, texture2D(shadowtex1, sc.xy).r);
            }
            float caust = computeCaustics(uwWorldPos.xz + uwWorldPos.y * 0.35, frameTimeCounter);
            float distFade = exp(-dist0 * 0.032);
            vec3 caustTint = mix(vec3(0.45, 0.92, 1.0), vec3(0.90, 0.98, 1.0), day);
            color += color * sunCol * caustTint * caust * uwUp * lit * skyLight * distFade * 1.45 * (1.0 - rainStrength * 0.75);
        }
        #endif
    }

    // === ATMOSPHERIC DISTANCE FOG & PHYSICAL UNDERWATER ABSORPTION ===
    if (!isSky && !isHand) {
        if (isEyeInWater == 1) {
            // Physical Beer-Lambert water absorption applied BEFORE underwater volumetric light shafts
            vec3 uwAbsorb = exp(-dist0 * vec3(0.095, 0.032, 0.018));
            float uwFog = 1.0 - exp(-dist0 * 0.030);
            vec3 uwScatter = mix(vec3(0.008, 0.024, 0.050), vec3(0.032, 0.165, 0.255), day);
            float upGlow = saturate(viewDirWorld.y * 0.6 + 0.4) * day;
            uwScatter += vec3(0.02, 0.10, 0.15) * upGlow;
            color = color * mix(vec3(1.0), uwAbsorb, 0.62);
            color = mix(color, uwScatter, saturate(uwFog));
        } else {
            float fogStart = far * mix(0.45, 0.20, rainStrength);
            float fogFactor = smoothstep(fogStart, far * 1.08, dist0);
            fogFactor = pow(fogFactor, 1.35) * mix(0.75, 0.92, rainStrength);
            vec3 horizonFog = evaluateSky(vec3(viewDirWorld.x, max(viewDirWorld.y, 0.04), viewDirWorld.z),
                    sunWorldDir, rainStrength, frameTimeCounter, false, false);
            color = mix(color, horizonFog, fogFactor);
        }
    }

    // === VOLUMETRIC GODRAYS / ATMOSPHERIC & UNDERWATER SUN SHAFTS ===
    #ifdef VOLUMETRIC_LIGHT
    if (isEyeInWater == 1 && !isHand && rainStrength < 0.92) {
        // Distinct 3D diagonal underwater light shafts focused by animated surface waves + blocked by real shadows!
        float maxRayDist = isSky ? 38.0 : min(dist0, 38.0);
        const int UW_STEPS = 16;
        float stepLen = maxRayDist / float(UW_STEPS);

        // Refracted light direction underwater (Snell's law pulls sunbeams slightly steeper downward!)
        vec3 uwLightDir = normalize(vec3(lightWorldDir.x * 0.72, max(abs(lightWorldDir.y), 0.35), lightWorldDir.z * 0.72));
        float cosAngle = dot(viewDirWorld, uwLightDir);
        float forwardBoost = 0.45 + 0.85 * pow(saturate(cosAngle * 0.5 + 0.5), 2.5);

        float shaftAccum = 0.0;
        for (int i = 0; i < UW_STEPS; i++) {
            float d = (float(i) + noiseVal) * stepLen;
            vec3 samplePlayer = viewDirWorld * d;

            // Real shadow check against opaque terrain/islands/bridges/caves
            vec3 sc = playerToShadowClip(samplePlayer, shadowModelView, shadowProjection);
            float shadowVis = 1.0;
            if (sc.x > 0.002 && sc.x < 0.998 && sc.y > 0.002 && sc.y < 0.998 && sc.z < 1.0) {
                shadowVis = step(sc.z, texture2D(shadowtex1, sc.xy).r);
            }

            if (shadowVis > 0.5) {
                // Project sample point upward along underwater sun direction to create crisp diagonal 3D light beams!
                vec3 sampleWorld = samplePlayer + cameraPosition;
                vec2 projXZ = sampleWorld.xz - (uwLightDir.xz / max(uwLightDir.y, 0.32)) * sampleWorld.y;

                // Dual-layer animated wave-focused light curtains (distinct visible shafts!)
                float b1 = fbm2D(projXZ * 0.24 + vec2(frameTimeCounter * 0.09, -frameTimeCounter * 0.07));
                float b2 = valueNoise2D(projXZ * 0.58 - vec2(frameTimeCounter * 0.14, frameTimeCounter * 0.11));
                float beam = smoothstep(0.46, 0.78, b1 * 0.68 + b2 * 0.32);
                beam = pow(beam, 1.55);

                // Fade gently with distance and depth below surface
                float atten = exp(-d * 0.042);
                shaftAccum += beam * atten;
            }
        }

        float shaftNorm = (shaftAccum / float(UW_STEPS)) * (maxRayDist / 26.0);
        vec3 shaftTint = mix(vec3(0.18, 0.42, 0.68), vec3(0.52, 0.94, 1.00), day);
        float timeStrength = mix(0.22, 1.0, day) * (1.0 - rainStrength * 0.75);
        vec3 uwBeams = shaftTint * (0.55 + sunCol * 0.45) * shaftNorm * forwardBoost * timeStrength * 0.85;
        color += min(uwBeams, vec3(0.75));
    } else if (isEyeInWater == 0 && sunWorldDir.y > -0.02 && rainStrength < 0.92) {
        float cosAngle = dot(viewDirWorld, lightWorldDir);
        // Henyey-Greenstein forward scattering phase
        float g = 0.70;
        float g2 = g * g;
        float phase = (1.0 - g2) / max(4.0 * PI * pow(1.0 + g2 - 2.0 * g * cosAngle, 1.5), 0.01);

        if (phase > 0.015) {
            float maxRayDist = isSky ? 68.0 : min(dist0, 68.0);
            const int VL_STEPS = 12;
            float stepLen = maxRayDist / float(VL_STEPS);
            float litSteps = 0.0;

            for (int i = 0; i < VL_STEPS; i++) {
                float d = (float(i) + noiseVal) * stepLen;
                vec3 samplePlayer = viewDirWorld * d;
                vec3 sc = playerToShadowClip(samplePlayer, shadowModelView, shadowProjection);
                if (sc.x > 0.002 && sc.x < 0.998 && sc.y > 0.002 && sc.y < 0.998 && sc.z < 1.0) {
                    float sd = texture2D(shadowtex0, sc.xy).r;
                    litSteps += step(sc.z, sd);
                } else {
                    litSteps += 1.0;
                }
            }

            float vlFactor = (litSteps / float(VL_STEPS)) * (maxRayDist / 68.0);
            float sunsetBoost = 1.0 + exp(-pow((sunWorldDir.y - 0.08) * 5.0, 2.0)) * 1.4;
            vec3 godray = sunCol * phase * vlFactor * 0.075 * sunsetBoost * (1.0 - rainStrength * 0.8);
            color += min(godray, vec3(0.85));
        }
    }
    #endif

    gl_FragData[0] = vec4(max(color, vec3(0.0)), 1.0);
}
