// Hardware-inspired Ray Tracing Library for Iris:
// 1. PCSS Variable-Penumbra Soft Shadows + Stained-Glass Colored Shadows
// 2. Reflective Shadow Map (RSM) World-Space Multi-Bounce Sun GI
// 3. 3D Screen-Space Ray-Traced GI & Emissive Bounce (SSRTGI)
// 4. 3D Ray-Marched Reflections with Binary Search Refinement

const float GOLDEN_ANGLE = 2.39996323;

// PCSS Soft Shadows with Blocker Search + Colored Translucent Shadows
vec3 computePcssShadow(
    vec3 playerPos,
    vec3 worldNormal,
    vec3 lightWorldDir,
    float noiseVal,
    sampler2D shadowTex0,
    sampler2D shadowTex1,
    sampler2D shadowColor0,
    mat4 shadowMV,
    mat4 shadowProj
) {
    float ndotl = dot(worldNormal, lightWorldDir);
    if (ndotl <= 0.0) {
        return vec3(0.0);
    }

    // Normal offset bias to eliminate shadow acne completely
    float distToCam = length(playerPos);
    float normalBias = (0.045 + distToCam * 0.0018) * (1.25 - ndotl * 0.7);
    vec3 biasedPos = playerPos + worldNormal * normalBias;
    vec3 shadowCoord = playerToShadowClip(biasedPos, shadowMV, shadowProj);

    if (shadowCoord.x <= 0.002 || shadowCoord.x >= 0.998 || shadowCoord.y <= 0.002 || shadowCoord.y >= 0.998 || shadowCoord.z >= 1.0) {
        return vec3(1.0);
    }

    float distortScale = getShadowDistortBias(shadowCoord.xy * 2.0 - 1.0);
    float depthBias = 0.00055 * distortScale;
    float baseTexel = 1.0 / float(shadowMapResolution);

    // Step 1: Blocker search (4-tap Vogel disk) to estimate real penumbra width
    float blockerDepthSum = 0.0;
    float blockerCount = 0.0;
    float searchRadius = baseTexel * 12.0 * SHADOW_SOFTNESS;

    for (int i = 0; i < 4; i++) {
        float r = sqrt((float(i) + 0.5) / 4.0) * searchRadius;
        float theta = float(i) * GOLDEN_ANGLE + noiseVal * 6.283185;
        vec2 offset = vec2(cos(theta), sin(theta)) * r;
        float d = texture2D(shadowTex1, shadowCoord.xy + offset).r;
        if (d < shadowCoord.z - depthBias) {
            blockerDepthSum += d;
            blockerCount += 1.0;
        }
    }

    float penumbra = 1.2 * SHADOW_SOFTNESS;
    if (blockerCount > 0.0) {
        float avgBlocker = blockerDepthSum / blockerCount;
        float receiverDist = max(shadowCoord.z - avgBlocker, 0.0);
        penumbra = clamp(1.2 + receiverDist * 260.0, 1.2, 14.0) * SHADOW_SOFTNESS;
    }

    // Step 2: Variable-penumbra PCF filter (12 taps) + stained-glass color transmission
    vec3 shadowSum = vec3(0.0);
    float filterRadius = baseTexel * penumbra;

    for (int i = 0; i < 12; i++) {
        float r = sqrt((float(i) + 0.5) / 12.0) * filterRadius;
        float theta = float(i) * GOLDEN_ANGLE + noiseVal * 6.283185;
        vec2 uv = shadowCoord.xy + vec2(cos(theta), sin(theta)) * r;

        float opaqueDepth = texture2D(shadowTex1, uv).r;
        float allDepth = texture2D(shadowTex0, uv).r;

        float litOpaque = step(shadowCoord.z - depthBias, opaqueDepth);
        float litAll = step(shadowCoord.z - depthBias, allDepth);

        if (litOpaque > 0.5 && litAll < 0.5) {
            // Ray passed through stained glass or water -> tint shadow!
            vec4 transCol = texture2D(shadowColor0, uv);
            shadowSum += mix(vec3(1.0), srgbToLinear(transCol.rgb), saturate(transCol.a * 0.85));
        } else {
            shadowSum += vec3(litOpaque);
        }
    }

    // Smooth fade at shadowDistance edge
    float edgeFade = smoothstep(shadowDistance * 0.82, shadowDistance, distToCam);
    return mix(shadowSum / 12.0, vec3(1.0), edgeFade);
}

// Reflective Shadow Map (RSM) World-Space Colored Sun-Bounce GI (captures off-screen terrain/walls!)
vec3 computeRsmBounceGI(
    vec3 playerPos,
    vec3 worldNormal,
    vec3 sunWorldDir,
    vec3 sunColor,
    float noiseVal,
    sampler2D shadowTex1,
    sampler2D shadowColor0,
    sampler2D shadowColor1,
    mat4 shadowMV,
    mat4 shadowProj,
    mat4 shadowMVInv,
    mat4 shadowProjInv
) {
    if (sunWorldDir.y < -0.05 || dot(sunColor, vec3(1.0)) < 0.01) {
        return vec3(0.0);
    }

    vec3 centerSC = playerToShadowClip(playerPos + worldNormal * 0.15, shadowMV, shadowProj);
    if (centerSC.x <= 0.03 || centerSC.x >= 0.97 || centerSC.y <= 0.03 || centerSC.y >= 0.97) {
        return vec3(0.0);
    }

    #if RT_GI_QUALITY == 1
    const int RSM_TAPS = 6;
    #elif RT_GI_QUALITY == 2
    const int RSM_TAPS = 10;
    #else
    const int RSM_TAPS = 14;
    #endif

    vec3 bounceAccum = vec3(0.0);
    float maxRadius = 0.042; // Covers ~10-16 blocks in shadow map space

    for (int i = 0; i < RSM_TAPS; i++) {
        float frac = (float(i) + 0.5) / float(RSM_TAPS);
        float r = frac * maxRadius;
        float theta = float(i) * GOLDEN_ANGLE + noiseVal * 6.283185;
        vec2 sampleUV = centerSC.xy + vec2(cos(theta), sin(theta)) * r;

        if (sampleUV.x <= 0.005 || sampleUV.x >= 0.995 || sampleUV.y <= 0.005 || sampleUV.y >= 0.995) {
            continue;
        }

        float sDepth = texture2D(shadowTex1, sampleUV).r;
        if (sDepth >= 0.999) continue;

        vec3 fluxAlbedo = srgbToLinear(texture2D(shadowColor0, sampleUV).rgb);
        vec3 fluxNormal = normalize(texture2D(shadowColor1, sampleUV).rgb * 2.0 - 1.0);

        // Approximate sample world position by inverting shadow distortion
        vec2 dNdc = sampleUV * 2.0 - 1.0;
        float dLen = length(dNdc);
        float undistort = (1.0 - SHADOW_DISTORT_FACTOR) / max(1.0 - dLen * SHADOW_DISTORT_FACTOR, 0.02);
        vec3 sClip = vec3(dNdc * undistort, (sDepth * 2.0 - 1.0) * 2.0);
        vec4 sView = shadowProjInv * vec4(sClip, 1.0);
        vec3 samplePlayerPos = (shadowMVInv * vec4(sView.xyz / sView.w, 1.0)).xyz;

        vec3 toSample = samplePlayerPos - playerPos;
        float distSq = dot(toSample, toSample);
        if (distSq < 0.08 || distSq > 260.0) continue;

        float dist = sqrt(distSq);
        vec3 dir = toSample / dist;

        float cosRecv = max(dot(worldNormal, dir), 0.0);
        float cosEmit = max(dot(fluxNormal, -dir), 0.08);
        float fluxSun = max(dot(fluxNormal, sunWorldDir), 0.15);

        // Weight by disk area (r) and physical inverse-square falloff
        float geom = (cosRecv * cosEmit * fluxSun * frac) / (1.0 + distSq * 0.18);
        bounceAccum += fluxAlbedo * geom;
    }

    return bounceAccum * sunColor * (1.85 / float(RSM_TAPS));
}

// 3D Screen-Space Ray-Traced Reflection (with 6-step binary refinement for crisp mirrors)
vec4 traceScreenSpaceReflection(
    vec3 viewPos,
    vec3 reflectViewDir,
    float roughness,
    float noiseVal,
    sampler2D depthTex,
    sampler2D sceneTex,
    mat4 proj,
    mat4 invProj
) {
    #ifndef RT_REFLECTIONS
    return vec4(0.0);
    #endif

    // Reject rays pointing strongly behind the camera
    if (reflectViewDir.z > 0.65) {
        return vec4(0.0);
    }

    #if RT_GI_QUALITY == 1
    const int MAX_STEPS = 24;
    #elif RT_GI_QUALITY == 2
    const int MAX_STEPS = 36;
    #else
    const int MAX_STEPS = 48;
    #endif

    float rayDist = length(viewPos);
    float stepSize = max(0.22, rayDist * 0.024);
    vec3 rayPos = viewPos + reflectViewDir * (0.08 + stepSize * noiseVal);

    vec3 prevPos = viewPos;
    bool hit = false;
    vec2 hitUV = vec2(0.0);

    for (int i = 0; i < MAX_STEPS; i++) {
        vec3 screen = viewToScreenPos(rayPos, proj);
        if (screen.x < 0.001 || screen.x > 0.999 || screen.y < 0.001 || screen.y > 0.999) {
            break;
        }
        if (screen.z < 0.0 || screen.z > 1.0) {
            break;
        }

        float sceneDepth = texture2D(depthTex, screen.xy).r;
        if (sceneDepth < 0.9999) {
            vec3 sceneView = screenToViewPos(screen.xy, sceneDepth, invProj);
            float thickness = sceneView.z - rayPos.z; // Remember viewZ is negative!
            if (thickness > 0.0 && thickness < max(1.25, stepSize * 2.6)) {
                // Binary search refinement for razor-sharp contact reflections
                vec3 lo = prevPos;
                vec3 hi = rayPos;
                for (int b = 0; b < 6; b++) {
                    vec3 mid = 0.5 * (lo + hi);
                    vec3 ms = viewToScreenPos(mid, proj);
                    float md = texture2D(depthTex, ms.xy).r;
                    vec3 mv = screenToViewPos(ms.xy, md, invProj);
                    if (mv.z - mid.z > 0.0) {
                        hi = mid;
                        hitUV = ms.xy;
                    } else {
                        lo = mid;
                    }
                }
                hit = true;
                break;
            }
        }

        prevPos = rayPos;
        stepSize *= 1.14;
        rayPos += reflectViewDir * stepSize;
    }

    if (!hit) {
        return vec4(0.0);
    }

    // Smooth edge fade near screen borders
    vec2 edge = smoothstep(vec2(0.0), vec2(0.08), hitUV) * smoothstep(vec2(1.0), vec2(0.92), hitUV);
    float confidence = edge.x * edge.y;
    vec3 color = texture2D(sceneTex, hitUV).rgb;
    return vec4(color, confidence);
}
