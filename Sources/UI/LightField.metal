// The light that flows out from the notch, pill or compact bar in a dark room.
// Written for FaceUnlock. The distance to the shape sets how bright the light is, and slow
// noise bends that distance, so the light drifts and curls like smoke and thins away
// without an edge.

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float valueNoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float a = hash21(i), b = hash21(i + float2(1, 0)), c = hash21(i + float2(0, 1)), d = hash21(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float fbm(float2 p) {
    float sum = 0.0, weight = 0.5;
    for (int i = 0; i < 4; i++) {
        sum += weight * valueNoise(p);
        p = p * 2.03 + 17.1;
        weight *= 0.5;
    }
    return sum;
}

/// Distance from `p` to a rounded box centred on the origin; negative inside.
static float roundedBox(float2 p, float2 extent, float radius) {
    float2 q = abs(p) - extent + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

[[ stitchable ]] half4 flowingLight(float2 position, half4 color,
                                    float2 centre, float2 halfSize, float radius,
                                    float reach, float time, float grow, float strength, float gain, float tintAmount) {
    float2 p = position - centre;
    // Inside the shape nothing shows; the shape itself is drawn over it.
    float d = max(roundedBox(p, halfSize, radius), 0.0);

    // Slow smoke: two layers of noise drifting in different directions.
    float2 drift = p * (0.85 / reach);
    float n1 = fbm(drift + float2(time * 0.16, -time * 0.11));
    float n2 = fbm(drift * 1.7 + float2(-time * 0.13, time * 0.09) + 7.3);
    float smoke = 0.5 * (n1 + n2);

    // Lobes of light that sweep slowly round the shape.
    float angle = atan2(p.y, p.x);
    float lobes = 0.5 + 0.5 * sin(angle * 2.0 + time * 0.55 + n1 * 3.2);
    float arc = pow(0.5 + 0.5 * cos(angle - time * 0.7), 5.0);

    // How far the light reaches here: it varies along the edge, and breathes.
    float breathe = 0.5 + 0.5 * sin(time * 2.0 * M_PI_F / 3.2);
    float reachHere = reach * grow * (0.95 + 0.34 * lobes + 0.3 * arc + 0.22 * (smoke - 0.5) + 0.06 * breathe);
    float x = d / max(reachHere, 1.0);

    // A long, soft tail: bright at the edge, thinning through a Gaussian and then to nothing.
    float tail = exp(-2.3 * pow(x, 1.15)) * (1.0 - smoothstep(0.7, 1.5, x));
    // Slow waves of light moving outward through it.
    float wave = 0.5 + 0.5 * sin(d / reach * 9.0 - time * 1.5 + smoke * 5.0);
    float light = tail * (0.8 + 0.2 * wave);
    // A close, bright edge.
    light += 0.45 * exp(-d / (reach * 0.06 + 1.0)) * grow;
    light *= strength * mix(0.88, 1.0, breathe);
    light = clamp(light, 0.0, 1.0);

    // White, a little cool in one place and warm in another.
    float3 tint = mix(float3(0.93, 0.97, 1.0), float3(1.0, 0.97, 0.93), smoothstep(0.3, 0.7, n2));
    // Max is pure white, the brightest colour there is.
    tint = mix(float3(1.0), tint, tintAmount);
    // `gain` above 1 is for displays that can show white brighter than white; elsewhere it clamps.
    return half4(half3(tint * light * gain), half(light));
}
