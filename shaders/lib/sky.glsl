// Physical Atmospheric Sky, Sun/Moon Disk, Volumetric Clouds, and Dimension Atmospheres

vec3 getSunColor(float sunHeight, float rainStrength) {
    float day = smoothstep(-0.08, 0.22, sunHeight);
    float sunset = exp(-pow((sunHeight - 0.04) * 7.0, 2.0));
    vec3 noon = vec3(1.00, 0.96, 0.90) * 2.45;
    vec3 golden = vec3(1.02, 0.50, 0.22) * 2.25;
    vec3 moon = vec3(0.28, 0.42, 0.74) * 0.11;

    vec3 sunCol = mix(noon, golden, sunset * 0.82);
    vec3 col = mix(moon, sunCol, day);
    return col * (1.0 - rainStrength * 0.72);
}

vec3 getAmbientSkyColor(float sunHeight, float rainStrength) {
    float day = smoothstep(-0.10, 0.25, sunHeight);
    float sunset = exp(-pow((sunHeight - 0.04) * 6.0, 2.0));
    vec3 dayAmb = vec3(0.40, 0.52, 0.70) * 0.36;
    vec3 sunsetAmb = vec3(0.50, 0.36, 0.32) * 0.32;
    vec3 nightAmb = vec3(0.014, 0.022, 0.046) * 0.45;
    vec3 rainAmb = vec3(0.22, 0.25, 0.30) * mix(0.12, 0.62, day);

    vec3 base = mix(nightAmb, mix(dayAmb, sunsetAmb, sunset * 0.65), day);
    return mix(base, rainAmb, rainStrength * 0.82);
}

vec3 evaluateSky(
    vec3 worldDir,
    vec3 sunWorldDir,
    float rainStrength,
    float frameTimeCounter,
    bool includeSunDisk,
    bool includeClouds
) {
    vec3 dir = normalize(worldDir);
    float sunHeight = sunWorldDir.y;
    float day = smoothstep(-0.10, 0.24, sunHeight);
    float sunset = exp(-pow((sunHeight - 0.04) * 6.0, 2.0));
    float up = saturate(dir.y);

    vec3 dayZenith = vec3(0.18, 0.38, 0.76);
    vec3 dayHorizon = vec3(0.64, 0.78, 0.92);
    vec3 sunsetZenith = vec3(0.20, 0.22, 0.42);
    vec3 sunsetHorizon = vec3(0.95, 0.52, 0.30);
    vec3 nightZenith = vec3(0.003, 0.006, 0.018);
    vec3 nightHorizon = vec3(0.010, 0.018, 0.038);

    vec3 zenith = mix(nightZenith, mix(dayZenith, sunsetZenith, sunset * 0.75), day);
    vec3 horizon = mix(nightHorizon, mix(dayHorizon, sunsetHorizon, sunset * 0.88), day);

    // Rain / storm overcast desaturation
    vec3 stormSky = vec3(0.20, 0.24, 0.30) * mix(0.22, 0.95, day);
    zenith = mix(zenith, stormSky * 0.75, rainStrength * 0.85);
    horizon = mix(horizon, stormSky, rainStrength * 0.85);

    vec3 sky = mix(horizon, zenith, pow(up, 0.52));

    if (dir.y < 0.0) {
        vec3 groundGlow = mix(vec3(0.03, 0.04, 0.05), horizon * 0.48, saturate(1.0 + dir.y * 2.5));
        sky = mix(horizon * 0.72, groundGlow, saturate(-dir.y * 3.0));
    }

    // Mie forward scattering around sun
    float sunCos = max(dot(dir, sunWorldDir), 0.0);
    float mieHalo = pow(sunCos, 10.0) * 0.35 + pow(sunCos, 96.0) * 1.4;
    vec3 mieCol = mix(vec3(1.0, 0.94, 0.82), vec3(1.1, 0.52, 0.22), sunset);
    sky += mieCol * mieHalo * day * (1.0 - rainStrength * 0.85);

    // Crisp sun and moon disks
    if (includeSunDisk) {
        float sunDisk = smoothstep(0.9986, 0.9994, sunCos);
        sky += mieCol * 16.0 * sunDisk * smoothstep(-0.04, 0.05, sunHeight) * (1.0 - rainStrength * 0.9);

        float moonCos = max(dot(dir, -sunWorldDir), 0.0);
        float moonHalo = pow(moonCos, 32.0) * 0.14;
        float moonDisk = smoothstep(0.9989, 0.9995, moonCos);
        float nightMask = smoothstep(0.05, -0.08, sunHeight) * (1.0 - rainStrength * 0.9);
        sky += vec3(0.68, 0.80, 1.0) * (moonHalo + moonDisk * 5.5) * nightMask;

        // Crisp twinkling stars at night
        if (nightMask > 0.05 && dir.y > 0.02) {
            vec2 starUv = dir.xz / (dir.y + 0.18) * 110.0;
            vec2 cell = floor(starUv);
            float h = hash12(cell);
            if (h > 0.9945) {
                vec2 f = fract(starUv) - 0.5;
                float starDot = smoothstep(0.35, 0.05, length(f));
                float twinkle = 0.65 + 0.35 * sin(frameTimeCounter * 2.4 + h * 120.0);
                vec3 starTint = mix(vec3(0.85, 0.92, 1.0), vec3(1.0, 0.90, 0.78), fract(h * 73.1));
                sky += starTint * starDot * twinkle * nightMask * 2.4 * smoothstep(0.02, 0.25, dir.y);
            }
        }
    }

    // Layered Procedural Volumetric Clouds
    #ifdef CLOUDS_ENABLED
    if (includeClouds && dir.y > 0.025) {
        vec2 cloudPlane = (dir.xz / max(dir.y, 0.06)) * 0.85 + vec2(frameTimeCounter * 0.012, frameTimeCounter * 0.005);
        float n1 = fbm2D(cloudPlane * 1.4);
        float n2 = fbm2D(cloudPlane * 2.9 - vec2(frameTimeCounter * 0.008, 0.0));
        float coverage = mix(0.46, 0.28, rainStrength);
        float density = smoothstep(coverage, coverage + 0.28, n1 * 0.75 + n2 * 0.25);
        float horizonFade = smoothstep(0.025, 0.22, dir.y);
        density *= horizonFade * 0.85;

        if (density > 0.001) {
            // Self-shadowing toward sun for 3D puffy cloud lighting
            vec2 sunStep = (sunWorldDir.xz / max(abs(sunWorldDir.y) + 0.35, 0.35)) * 0.14;
            float nSun = fbm2D((cloudPlane + sunStep) * 1.4);
            float cloudLit = saturate(1.0 - (nSun - n1) * 3.8);

            vec3 cloudBright = mix(vec3(0.14, 0.18, 0.28), mix(vec3(1.05, 1.02, 0.98), vec3(1.20, 0.62, 0.34), sunset), day);
            vec3 cloudDark = mix(vec3(0.04, 0.06, 0.11), mix(vec3(0.36, 0.44, 0.58), vec3(0.38, 0.22, 0.28), sunset), day);
            cloudBright = mix(cloudBright, stormSky * 0.95, rainStrength * 0.85);
            cloudDark = mix(cloudDark, stormSky * 0.42, rainStrength * 0.85);

            vec3 cloudCol = mix(cloudDark, cloudBright, cloudLit);
            // Silver lining near sun
            cloudCol += mieCol * pow(sunCos, 6.0) * 0.45 * day * (1.0 - rainStrength);
            sky = mix(sky, cloudCol, density);
        }
    }
    #endif

    return sky;
}
