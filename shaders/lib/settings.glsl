// AdrielRTX_PT Configurable Settings (parsed by Iris Shader Settings UI)

#define RT_GI_QUALITY 2 // [1 2 3]
#define RT_REFLECTIONS // Toggle 3D Ray-Marched Reflections
#define VOLUMETRIC_LIGHT // Toggle Volumetric Sun Godrays
#define CLOUDS_ENABLED // Toggle Volumetric Procedural Clouds
#define WATER_WAVES // Toggle Animated Water Waves & Caustics
#define BLOOM_ENABLED // Toggle HDR Bloom Glow
#define RAIN_PUDDLES // Toggle Reflective Wet Surfaces During Rain
#define WIND_ANIMATION // Toggle Gentle Wind Sway on Foliage

#define SHADOW_SOFTNESS 1.0 // [0.5 0.75 1.0 1.5 2.0]
#define EXPOSURE_MULT 0.85 // [0.65 0.75 0.85 0.95 1.05 1.20]
#define GI_INTENSITY 0.80 // [0.4 0.6 0.80 1.0 1.25 1.5]
#define COLOR_SATURATION 0.78 // [0.60 0.68 0.74 0.78 0.84 0.90 1.00]

const int shadowMapResolution = 2048;
const float shadowDistance = 160.0;
const float shadowDistanceRenderMul = 1.0;
const float shadowIntervalSize = 2.0;
const float sunPathRotation = -32.0;
const int noiseTextureResolution = 256;

const float ambientOcclusionLevel = 0.85;
const bool generateShadowMipmap = false;
const bool shadowHardwareFiltering = false;
