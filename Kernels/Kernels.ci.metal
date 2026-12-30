#include <metal_stdlib>
#include <CoreImage/CoreImage.h>

using namespace metal;

extern "C" float4 emulsionVignette(coreimage::sample_t src,
                                   float4 color,
                                   float alpha,
                                   float start,
                                   float end,
                                   float2 size,
                                   coreimage::destination dest) {
    float2 uv = dest.coord() / size;
    float d = distance(uv, float2(0.5));
    float t = clamp((d - start) / max(end - start, 0.00001), 0.0, 1.0);
    float p = t * t * (3.0 - 2.0 * t) * alpha;
    return mix(src, color, p);
}

extern "C" float4 emulsionGrain(coreimage::sample_t src,
                                coreimage::sampler grainTex,
                                float amount,
                                coreimage::destination dest) {
    float g = grainTex.sample(grainTex.coord()).r;
    float3 c = src.rgb;
    float lum = dot(c, float3(0.299, 0.587, 0.114));
    float lumf = smoothstep(0.75, 1.0, lum);

    float3 col;
    col.r = c.r <= 0.5 ? 2.0 * c.r * g : 1.0 - 2.0 * (1.0 - c.r) * (1.0 - g);
    col.g = c.g <= 0.5 ? 2.0 * c.g * g : 1.0 - 2.0 * (1.0 - c.g) * (1.0 - g);
    col.b = c.b <= 0.5 ? 2.0 * c.b * g : 1.0 - 2.0 * (1.0 - c.b) * (1.0 - g);
    col = 0.5 * (col * g * 1.75) + 0.5 * col;

    float k = amount * 0.45 * (1.0 - lumf);
    return float4(mix(c, col, k), src.a);
}

extern "C" float4 emulsionSoftFocus(coreimage::sample_t src,
                                    coreimage::sample_t blurred,
                                    float2 size,
                                    float colorMultiplier,
                                    float maskRadius,
                                    float strength,
                                    coreimage::destination dest) {
    float2 uv = dest.coord() / size;
    float r = maskRadius <= 0.0 ? 1.0 : clamp(distance(uv, float2(0.5)) / maskRadius, 0.0, 1.0);
    float3 c = 1.0 - (1.0 - src.rgb) * (1.0 - blurred.rgb * 0.75);
    c = c * blurred.rgb * 1.5 + c * c * (1.0 - blurred.rgb * 1.5);
    c *= colorMultiplier;
    return float4(mix(src.rgb, c, r * strength), src.a);
}

extern "C" float4 emulsionAberration(coreimage::sampler imageTex,
                                      float2 size,
                                      float strength,
                                      float falloff,
                                      coreimage::destination dest) {
    float2 p = dest.coord();
    float2 d = p / size - 0.5;
    float k = strength * falloff * 0.05;
    float2 off = d * k * size;
    float r = imageTex.sample(imageTex.transform(p + off)).r;
    float g = imageTex.sample(imageTex.transform(p)).g;
    float b = imageTex.sample(imageTex.transform(p - off)).b;
    return float4(r, g, b, 1.0);
}
