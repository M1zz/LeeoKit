//
//  LeeoEffects.metal
//  LeeoKit
//
//  진짜 같은 효과 셋 — 타오르는 불, 그 위의 아지랑이, 유리에 맺혀 흐르는 빗방울.
//  SwiftUI 가 불러 쓰는 셰이더다(→ Effects/LeeoEffects.swift). 그림 파일 없이 모두 식으로 그린다.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// MARK: - 잡음

static float leeoHash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float leeoNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(leeoHash(i), leeoHash(i + float2(1, 0)), u.x),
               mix(leeoHash(i + float2(0, 1)), leeoHash(i + float2(1, 1)), u.x), u.y);
}

/// 여러 겹의 잡음. 겹마다 조금 돌려서 격자 무늬가 비치지 않게 한다.
static float leeoFbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * leeoNoise(p);
        p = float2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8) * 2.03 + 11.7;
        a *= 0.5;
    }
    return v;
}

// MARK: - 불

/// 아래에서 위로 타오르는 불. 불투명한 도형에 `colorEffect` 로 입힌다.
/// 뜨거운 속은 희고, 밖으로 갈수록 노랑 → 주황 → 검붉은색으로 식는다. 불티가 함께 날아오른다.
[[ stitchable ]] half4 leeoFlame(float2 position, half4 color, float2 size, float time, float intensity) {
    float v = 1.0 - position.y / size.y;            // 0 = 바닥, 1 = 꼭대기
    float2 q = float2(position.x / size.y, v);      // 높이를 1 로 둔 자리

    // 바람에 휘는 결
    float2 warp = float2(leeoFbm(q * 2.0 + float2(0.0, -time * 0.9)),
                         leeoFbm(q * 2.0 + float2(5.2, -time * 1.1))) - 0.5;
    // 큰 불길과 잔 혀
    float body = leeoFbm(float2(q.x * 3.0, q.y * 1.2 - time * 1.5) + warp * 0.9);
    float tongue = leeoFbm(float2(q.x * 7.0, q.y * 2.2 - time * 2.6) + warp * 1.5 + 3.1);
    float shape = body * 0.62 + tongue * 0.38;

    // 위로 갈수록 꺼진다
    float h = v / max(intensity, 0.05);
    float f = saturate(shape * 1.7 + 0.18 - h * 1.35);

    // 양옆은 부드럽게
    float ux = position.x / size.x;
    float edge = min(size.y * 0.35 / size.x, 0.2);
    f *= smoothstep(0.0, edge, ux) * smoothstep(1.0, 1.0 - edge, ux);
    f *= smoothstep(1.0, 0.8, v);                   // 틀 꼭대기에서 잘리지 않게

    // 불은 빛을 낸다 — 테두리를 긋지 않고, 뜨거운 만큼 밝아지게 둔다(검붉은 가장자리는 실제 불에 없다).
    float e = pow(f, 1.7);
    float3 col = float3(1.0, 0.36, 0.06) * e * 1.5
               + float3(1.0, 0.78, 0.36) * pow(e, 2.6) * 1.3
               + float3(1.0, 0.95, 0.80) * pow(e, 6.0) * 0.6;
    col *= 0.80 + 0.40 * tongue;                    // 불 속에도 결이 있다
    float alpha = saturate(e * 1.5) * 0.55;         // 반쯤만 가리고 나머지는 빛으로 더한다
    // 둘레에 번지는 불빛
    col += float3(1.0, 0.42, 0.10) * exp(-h * 3.2) * 0.10 * smoothstep(0.0, edge, ux) * smoothstep(1.0, 1.0 - edge, ux) * smoothstep(1.0, 0.6, v);

    // 불티
    float2 sp = float2(q.x * 9.0, q.y * 4.0 - time * 1.9);
    float2 id = floor(sp);
    float2 sf = fract(sp) - 0.5;
    float n = leeoHash(id);
    float2 at = float2((n - 0.5) * 0.6 + sin(time * 3.0 + n * 40.0) * 0.12, (leeoHash(id + 17.0) - 0.5) * 0.6);
    float spark = smoothstep(0.07, 0.0, length((sf - at) * float2(1.0, 2.25)));
    spark *= step(0.72, leeoHash(id + 5.0)) * smoothstep(1.0, 0.35, h) * smoothstep(0.05, 0.3, v);
    col += float3(1.0, 0.72, 0.30) * spark;
    alpha = max(alpha, spark * 0.5);

    return half4(half3(col), half(alpha)) * color.a;
}

// MARK: - 아지랑이

/// 뜨거운 공기에 풍경이 일렁인다. `distortionEffect` 로 입힌다.
/// `origin` 은 열이 나는 자리(가운데 아래), `halfWidth` 는 그 폭의 반, `rise` 는 일렁임이 닿는 높이.
[[ stitchable ]] float2 leeoHeatHaze(float2 position, float time, float strength,
                                     float2 origin, float halfWidth, float rise) {
    float up = (origin.y - position.y) / rise;      // 0 = 열 자리, 1 = 닿는 끝
    if (up < 0.0 || up > 1.0) { return position; }
    float spread = halfWidth * (1.0 + up * 0.35);
    float side = smoothstep(spread, spread * 0.55, abs(position.x - origin.x));
    float amount = strength * side * smoothstep(1.0, 0.25, up) * smoothstep(0.0, 0.08, up);

    float2 p = float2(position.x * 0.030, position.y * 0.045 + time * 2.4);
    float dx = leeoNoise(p) + 0.5 * leeoNoise(p * 2.3 + 7.0) - 0.75;
    float dy = leeoNoise(p * 1.7 + 19.0) - 0.5;
    return position + float2(dx * 1.4, dy * 0.6) * amount;
}

// MARK: - 연기

/// 아래에서 피어올라 흩어지는 연기.
[[ stitchable ]] half4 leeoSmoke(float2 position, half4 color, float2 size, float time, float intensity) {
    float v = 1.0 - position.y / size.y;
    float2 q = float2(position.x / size.y, v);
    float2 warp = float2(leeoFbm(q * 1.6 + float2(0.0, -time * 0.25)),
                         leeoFbm(q * 1.6 + float2(4.1, -time * 0.3))) - 0.5;
    float n = leeoFbm(float2(q.x * 2.2, q.y * 1.5 - time * 0.45) + warp * 1.3);
    float n2 = leeoFbm(float2(q.x * 4.5, q.y * 3.0 - time * 0.7) + warp * 2.0 + 9.0);
    float f = saturate(n * 1.9 - 0.35 - v / max(intensity, 0.05) * 0.9);
    float ux = position.x / size.x;
    f *= smoothstep(0.0, 0.2, ux) * smoothstep(1.0, 0.8, ux) * smoothstep(1.0, 0.75, v);
    float alpha = smoothstep(0.05, 0.6, f) * 0.72;
    float3 col = mix(float3(0.20, 0.20, 0.22), float3(0.62, 0.62, 0.66), n2);
    return half4(half3(col * alpha), half(alpha)) * color.a;
}

// MARK: - 눈

/// 내리는 눈. 가까운 눈송이는 크고 빠르게, 먼 눈송이는 작고 느리게 — 바람에 조금씩 흔들린다.
[[ stitchable ]] half4 leeoSnow(float2 position, half4 color, float2 size, float time, float amount) {
    float2 uv = position / size.y;
    float a = 0.0;
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float2 p = uv * (5.0 + fi * 4.5);
        p.y -= time * (0.9 + fi * 0.25);
        p.x += sin(time * 0.5 + fi * 1.7 + p.y * 0.35) * 0.5 + fi * 3.3;
        float2 id = floor(p);
        float2 f = fract(p) - 0.5;
        float n = leeoHash(id + fi * 17.0);
        float2 at = (float2(leeoHash(id + fi * 5.0 + 1.3), leeoHash(id + fi * 9.0 + 7.1)) - 0.5) * 0.7;
        float r = 0.05 + 0.09 * n;
        a += smoothstep(r, r * 0.2, length(f - at)) * step(leeoHash(id + fi * 3.0 + 4.4), amount) * (1.0 - fi * 0.14);
    }
    a = saturate(a) * 0.95;
    return half4(half3(a), half(a)) * color.a;
}

// MARK: - 안개

/// 낮게 깔려 천천히 흐르는 안개.
[[ stitchable ]] half4 leeoFog(float2 position, half4 color, float2 size, float time, float amount) {
    float2 q = position / size.y;
    float n = leeoFbm(q * 1.6 + float2(time * 0.05, 0.0));
    float n2 = leeoFbm(q * 3.0 + float2(-time * 0.08, time * 0.02) + n);
    float a = smoothstep(0.30, 0.80, n * 0.6 + n2 * 0.5) * amount * (0.5 + 0.5 * position.y / size.y);
    return half4(half3(float3(0.86, 0.89, 0.92) * a), half(a)) * color.a;
}

// MARK: - 별

/// 깜박이는 별과 가끔 지나가는 별똥별.
[[ stitchable ]] half4 leeoStars(float2 position, half4 color, float2 size, float time, float amount) {
    float2 uv = position / size.y;
    float a = 0.0;
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float2 p = uv * (16.0 + fi * 14.0) + fi * 7.3;
        float2 id = floor(p);
        float2 f = fract(p) - 0.5;
        float n = leeoHash(id + fi * 11.0);
        float2 at = (float2(leeoHash(id + 1.3), leeoHash(id + 7.7)) - 0.5) * 0.8;
        float twinkle = 0.55 + 0.45 * sin(time * (0.8 + 3.0 * n) + n * 40.0);
        float r = 0.05 + 0.07 * n;
        a += smoothstep(r, 0.0, length(f - at)) * twinkle * step(leeoHash(id + 4.1), 0.2 + 0.6 * amount) * (1.0 - fi * 0.2);
    }
    float period = mix(9.0, 3.0, amount);
    float k = floor(time / period);
    float ph = fract(time / period) * period;
    float2 start = float2(leeoHash(float2(k, 1.0)) * size.x / size.y * 0.8, leeoHash(float2(k, 5.0)) * 0.4);
    float2 dir = normalize(float2(1.0, 0.42));
    float2 d = uv - (start + dir * ph * 1.6);
    float along = dot(d, -dir);
    float across = abs(d.x * dir.y - d.y * dir.x);
    a += smoothstep(0.006, 0.0, across) * smoothstep(0.3, 0.0, along) * step(0.0, along) * smoothstep(0.6, 0.35, ph);
    a = saturate(a);
    return half4(half3(float3(0.92, 0.95, 1.0) * a), half(a)) * color.a;
}

// MARK: - 오로라

/// 밤하늘에 일렁이는 빛의 장막.
[[ stitchable ]] half4 leeoAurora(float2 position, half4 color, float2 size, float time, float amount) {
    float2 uv = position / size;
    float3 col = float3(0.0);
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float x = uv.x * (1.5 + fi * 0.7) + fi * 3.1;
        float wave = leeoFbm(float2(x * 1.2 + time * 0.05 * (fi + 1.0), fi * 7.0));
        float d = uv.y - (0.30 + fi * 0.10 + (wave - 0.5) * 0.35);
        float rays = 0.55 + 0.45 * leeoNoise(float2(x * 22.0 + wave * 6.0, time * 0.3));
        float band = (d < 0.0 ? exp(d * 6.0) : exp(-d * 38.0)) * rays;
        col += mix(float3(0.20, 1.0, 0.55), float3(0.55, 0.30, 1.0), saturate(-d * 3.0 + fi * 0.25)) * band * 0.5;
    }
    col *= amount;
    float a = saturate(max(col.r, max(col.g, col.b)));
    return half4(half3(col), half(a)) * color.a;
}

// MARK: - 햇살

/// 왼쪽 위에서 쏟아지는 햇살.
[[ stitchable ]] half4 leeoSunbeams(float2 position, half4 color, float2 size, float time, float amount) {
    float2 d = position - float2(-0.10, -0.15) * size;
    float ang = atan2(d.y, d.x);
    float dist = length(d) / size.y;
    float rays = leeoNoise(float2(ang * 9.0 + time * 0.08, 1.0)) * 0.6 + leeoNoise(float2(ang * 23.0 - time * 0.12, 5.0)) * 0.4;
    rays = smoothstep(0.35, 0.9, rays);
    float a = saturate((rays * exp(-dist * 1.3) * 0.55 + exp(-dist * 3.5) * 0.6) * amount);
    return half4(half3(float3(1.0, 0.93, 0.72) * a), half(a)) * color.a;
}

// MARK: - 번개

/// 가끔 내리치는 번개. 줄기가 보이고 하늘이 잠깐 밝아진다(깜박임은 한 번에 두 번까지만).
[[ stitchable ]] half4 leeoLightning(float2 position, half4 color, float2 size, float time, float amount) {
    float2 uv = position / size.y;
    float period = mix(7.0, 2.8, amount);
    float k = floor(time / period);
    float ph = fract(time / period) * period;
    float flash = exp(-ph * 7.0) + 0.7 * exp(-max(ph - 0.22, 0.0) * 9.0) * step(0.22, ph);
    float x = (leeoHash(float2(k, 2.0)) * 0.6 + 0.2) * size.x / size.y
            + (leeoFbm(float2(uv.y * 3.0, k * 13.0)) - 0.5) * 0.35
            + (leeoNoise(float2(uv.y * 18.0, k * 5.0)) - 0.5) * 0.04;
    float d = abs(uv.x - x);
    float reach = 0.55 + 0.4 * leeoHash(float2(k, 9.0));
    float bolt = (smoothstep(0.005, 0.0, d) + exp(-d * 45.0) * 0.6) * smoothstep(reach, reach - 0.05, uv.y);
    float a = saturate(bolt * saturate(flash) + flash * 0.16);
    return half4(half3(float3(0.82, 0.87, 1.0) * a), half(a)) * color.a;
}

// MARK: - 물빛

/// 물 아래에 어른거리는 빛 그물.
[[ stitchable ]] half4 leeoCaustics(float2 position, half4 color, float2 size, float time, float amount) {
    float2 p = position / size.y * 6.0;
    float t = time * 0.5;
    float2 w = p + (float2(leeoFbm(p * 0.6 + t * 0.2), leeoFbm(p * 0.6 + 7.0 - t * 0.2)) - 0.5) * 1.8;
    float a1 = 1.0 - abs(2.0 * leeoFbm(w * 1.1 + float2(t * 0.3, 0.0)) - 1.0);
    float a2 = 1.0 - abs(2.0 * leeoFbm(w * 1.7 + float2(4.0, -t * 0.25)) - 1.0);
    float a = saturate((pow(a1, 10.0) + pow(a2, 10.0) * 0.6) * amount * 0.5);
    return half4(half3(float3(0.75, 0.95, 1.0) * a), half(a)) * color.a;
}

// MARK: - 반짝이

/// 빛나는 점 하나 — 밝은 심, 가로세로로 뻗는 빛살, 짧은 대각 빛살, 둘레의 번짐.
static float leeoGlint(float2 d, float s) {
    float len = length(d);
    float core = exp(-len * len / (0.0025 * s * s + 0.00001));
    float rays = exp(-abs(d.x) * 60.0 / s) * exp(-abs(d.y) * 7.0 / s) + exp(-abs(d.y) * 60.0 / s) * exp(-abs(d.x) * 7.0 / s);
    float2 r = float2(d.x + d.y, d.x - d.y) * 0.7071;
    float diag = exp(-abs(r.x) * 80.0 / s) * exp(-abs(r.y) * 14.0 / s) + exp(-abs(r.y) * 80.0 / s) * exp(-abs(r.x) * 14.0 / s);
    return core + rays + diag * 0.45 + exp(-len * 9.0 / s) * 0.25;
}

/// 크고 작은 반짝임이 저마다의 박자로 피었다 진다. 큰 것은 빛살이 길고, 사이사이 고운 가루가 깜박인다.
[[ stitchable ]] half4 leeoSparkle(float2 position, half4 color, float2 size, float time, float amount) {
    float3 col = float3(0.0);
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float2 p = position / (16.0 + 18.0 * fi) + fi * 7.7;
        float2 id = floor(p);
        float n = leeoHash(id + fi * 3.0);
        float2 d = fract(p) - 0.5 - (float2(leeoHash(id + 1.3), leeoHash(id + 7.7)) - 0.5) * 0.5;
        float twinkle = pow(max(0.0, sin(time * (1.2 + 2.2 * n) + n * 50.0)), 6.0);
        float s = max((0.45 + 0.55 * leeoHash(id + 2.2)) * twinkle * (0.6 + 0.25 * fi), 0.001);
        float there = step(leeoHash(id + 4.1), (0.22 + 0.40 * amount) / (1.0 + fi * 0.5));
        float3 tint = mix(float3(1.0, 0.93, 0.70), float3(0.80, 0.90, 1.0), step(0.7, leeoHash(id + 6.6)));
        col += tint * leeoGlint(d, s) * twinkle * there;
    }
    float2 dp = position / 5.0;
    float2 id = floor(dp);
    float dust = step(0.993 - 0.006 * amount, leeoHash(id)) * pow(max(0.0, sin(time * 3.0 + leeoHash(id + 1.0) * 40.0)), 4.0);
    col += float3(1.0, 0.88, 0.55) * dust * smoothstep(0.32, 0.05, length(fract(dp) - 0.5)) * 0.7;
    col = saturate(col);
    return half4(half3(col), half(max(col.r, max(col.g, col.b)))) * color.a;
}

// MARK: - 홀로그램

/// 홀로그램 포일 카드. `tilt` 는 카드를 기울인 정도(−1...1) — 기울이면 무지개가 흐르고 글리터가 번쩍인다.
/// 세 겹이다: 세로 줄 격자가 든 무지개 띠, 조각마다 기울기가 달라 각도가 맞을 때만 빛나는 글리터, 빛이 닿은 자리의 눈부심.
/// 그려진 자리에만 입혀지고, 밝은 곳일수록 더 강하게 빛난다.
[[ stitchable ]] half4 leeoFoil(float2 position, half4 color, float2 size, float time, float amount, float2 tilt) {
    float2 uv = position / size;
    float lum = dot(float3(color.rgb), float3(0.299, 0.587, 0.114));
    float2 light = float2(0.5, 0.5) + tilt * 0.45;
    float reach = exp(-pow(distance(uv, light) * 1.6, 2.0));

    float bar = floor(position.x / 9.0);
    float band = uv.x * 1.1 + uv.y * 0.8 + tilt.x * 0.9 + tilt.y * 0.6 + leeoHash(float2(bar, 1.0)) * 0.10;
    float3 rainbow = 0.5 + 0.5 * cos(6.2831 * (band * 1.6 + float3(0.0, 0.33, 0.67)));
    float groove = 0.75 + 0.25 * sin(position.x / 9.0 * 6.2831);

    float3 glitter = float3(0.0);
    for (int i = 0; i < 2; i++) {
        float fi = float(i);
        float2 p = position / (5.0 + 6.0 * fi) + fi * 13.7;
        float2 id = floor(p);
        float2 facet = float2(leeoHash(id + 1.7), leeoHash(id + 8.3)) * 2.0 - 1.0;
        float align = 1.0 - length(facet - tilt * 1.2 - (uv - 0.5) * 0.8) * 0.9;
        float spark = pow(saturate(align), 10.0) * smoothstep(0.5, 0.15, length(fract(p) - 0.5)) * step(0.45, leeoHash(id + 3.3));
        glitter += spark * (0.6 + 0.4 * cos(6.2831 * (leeoHash(id + 5.1) + float3(0.0, 0.33, 0.67))));
    }

    float glare = exp(-pow(distance(uv, light) * 2.6, 2.0));
    float3 add = rainbow * groove * (0.20 + 0.50 * reach) * (0.35 + 0.65 * lum)
               + glitter * 0.9 * (0.3 + 0.7 * reach)
               + float3(1.0) * glare * 0.26;
    return half4(color.rgb + half3(add * amount) * color.a, color.a);
}

// MARK: - 타서 사라지기

/// 종이가 타들어 가듯 사라진다. `progress` 0 = 그대로, 1 = 다 탐. 타는 가장자리에 불씨가 인다.
[[ stitchable ]] half4 leeoBurnAway(float2 position, half4 color, float2 size, float progress) {
    float n = leeoFbm(position / size.y * 4.0 + 3.0);
    float edge = n - (progress * 1.3 - 0.15);
    if (edge < 0.0) { return half4(0.0); }
    float ember = smoothstep(0.07, 0.0, edge) * step(0.001, progress);
    float charred = smoothstep(0.20, 0.05, edge) * step(0.001, progress);
    float3 col = float3(color.rgb) * (1.0 - 0.75 * charred);
    col = mix(col, float3(1.0, 0.55, 0.10) * float(color.a), ember);
    col += float3(1.0, 0.85, 0.4) * smoothstep(0.02, 0.0, edge) * float(color.a) * step(0.001, progress);
    return half4(half3(col), color.a);
}

// MARK: - 물결

/// 수면에 빗방울이 떨어져 번지는 동그란 물결. `distortionEffect` 로 입힌다.
[[ stitchable ]] float2 leeoRipples(float2 position, float2 size, float time, float amount) {
    float2 off = float2(0.0);
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float period = 2.2 + 0.5 * fi;
        float k = floor(time / period + fi * 0.37);
        float ph = fract(time / period + fi * 0.37);
        float2 d = position - float2(leeoHash(float2(k, fi)), leeoHash(float2(k + 9.0, fi + 3.0))) * size;
        float len = max(length(d), 0.001);
        float w = len - ph * size.y * 0.6;
        off += d / len * sin(w * 0.12) * exp(-abs(w) * 0.03) * (1.0 - ph);
    }
    return position + off * amount * 8.0;
}

// MARK: - 유리에 맺힌 빗방울

/// 방울 하나. `d` 는 방울 가운데에서 잰 자리(pt), `r` 은 반지름(pt).
/// 돌려주는 값: xy = 빛이 꺾여 밀리는 거리(pt), z = 방울이 덮은 정도, w = 밝기(반사광 − 테두리 그늘).
/// 방울은 볼록 렌즈라 뒤 풍경이 작게 뒤집혀 맺히고, 꺾임은 방울 크기에 비례한다.
static float4 leeoDrop(float2 d, float r) {
    float2 u = d / r;
    float len = length(u);
    float m = smoothstep(1.0, 0.82, len);
    float rim = smoothstep(0.55, 1.0, len);                         // 가장자리는 빛이 빠져나가지 못해 어둡다
    float spot = smoothstep(0.22, 0.0, length(u - float2(-0.36, -0.42)));   // 하늘이 비친 점
    float belly = smoothstep(0.9, 0.2, length(u - float2(0.2, 0.45))) * 0.10; // 아래쪽에 모인 빛
    return float4(d * 1.9, 1.0, spot * 0.55 + belly - rim * 0.30) * m;
}

/// 미끄러지는 방울 한 겹. 방울은 맺혀 머물다 주르륵 흘러내리고, 지나간 길에 잔방울을 남긴다.
static float4 leeoSlidingDrops(float2 uv, float h, float t, float cols, float amount) {
    float2 cell = float2(1.0 / cols, 2.6 / cols);
    float col = floor(uv.x / cell.x);
    float2 p = float2(uv.x / cell.x, uv.y / cell.y - t * 0.32 + leeoHash(float2(col, 7.0)) * 13.0);
    float2 id = floor(p);
    float2 f = fract(p) - 0.5;
    float n = leeoHash(id);
    float there = step(leeoHash(id + 31.0), amount);

    // 칸은 0.32 칸/초로 내려간다. 방울은 칸 안에서 같은 빠르기로 거슬러 올라 화면에서는 **멈춰 있다가**(맺힘),
    // 무거워지면 주르륵 미끄러진다. 화면에서 위로 올라가는 순간은 없다.
    float hold = 0.76 / 0.32;
    float slide = 0.45 + 0.35 * leeoHash(id + 13.0);
    float ph = fract(t / (hold + slide) + n) * (hold + slide);
    float y = ph < hold ? 0.38 - 0.32 * ph : -0.38 + 0.76 * smoothstep(0.0, 1.0, (ph - hold) / slide);
    float x = (n - 0.5) * 0.5;
    x += sin(uv.y * 38.0 + n * 20.0) * 0.05;        // 곧게 떨어지지 않고 조금 비틀거린다

    float r = cell.x * (0.13 + 0.07 * leeoHash(id + 3.0));
    float2 d = (f - float2(x, y)) * cell;
    d.y *= d.y < 0.0 ? 0.72 : 1.0;                  // 흐르는 방울은 위가 뾰족하고 아래가 둥글다
    float4 drop = leeoDrop(d * h, r * h);

    // 지나간 길
    float above = step(f.y, y) * smoothstep(-0.5, y, f.y);
    float2 tf = float2(f.x - x, fract(f.y * 7.0) - 0.5);
    float2 td = float2(tf.x * cell.x, tf.y * cell.y / 7.0);
    float4 trail = leeoDrop(td * h, r * 0.36 * h) * above;
    float wipe = smoothstep(r * 0.9, r * 0.4, abs(d.x)) * above;

    float4 result = drop + trail * (1.0 - drop.z);
    result.z = max(result.z, wipe * 0.5);
    return result * there;
}

/// 제자리에 맺혔다 마르는 잔방울.
static float4 leeoBeads(float2 uv, float h, float t, float scale, float amount) {
    float2 p = uv * scale;
    float2 id = floor(p);
    float2 f = fract(p) - 0.5;
    float n = leeoHash(id + scale);
    float2 at = (float2(leeoHash(id + 3.1), leeoHash(id + 9.7)) - 0.5) * 0.6;
    float life = fract(t * 0.05 + n);
    float fade = smoothstep(0.0, 0.03, life) * smoothstep(1.0, 0.6, life);
    float r = 0.07 + 0.15 * leeoHash(id + 5.5);
    return leeoDrop((f - at) / scale * h, r / scale * h) * fade * step(leeoHash(id + 1.7), amount * 0.7);
}

// 워치는 뒤 화면을 읽어 오는 효과(Layer)가 없다. 스위프트 쪽도 워치에서는 효과를 통째로 뺀다.
// MARK: - 만지는 것 (김 서림 · 은박 · 빛 훑기)

/// 유리에 서린 김 — 뿌연 막에 고운 물기 얼룩이 진다. 닦인 자리는 Swift 쪽 가림막이 걷어 낸다.
[[ stitchable ]] half4 leeoMist(float2 position, half4 color, float2 size, float time, float amount) {
    float cloud = leeoFbm(position / 110.0 + 4.0);
    float fine = leeoNoise(position / 2.2);
    float a = saturate((0.30 + 0.30 * amount) + 0.22 * (cloud - 0.5) + 0.04 * (fine - 0.5));
    float3 tint = float3(0.86, 0.90, 0.94);
    return half4(half3(tint * a), half(a));
}

/// 긁는 은박 — 한 방향으로 빗질한 금속 결에, 기울기를 따라 밝은 띠가 흐른다.
[[ stitchable ]] half4 leeoSilver(float2 position, half4 color, float2 size, float time, float amount, float2 tilt) {
    float2 uv = position / size;
    float streak = leeoNoise(float2(position.x / 70.0, position.y * 1.4)) * 0.6
                 + leeoNoise(float2(position.x / 18.0, position.y * 2.6 + 9.0)) * 0.4;
    float grain = leeoHash(floor(position * 2.0)) - 0.5;
    float band = exp(-pow((uv.x + uv.y * 0.45 - 0.72 - tilt.x * 0.55) * 3.2, 2.0));
    float band2 = exp(-pow((uv.x + uv.y * 0.45 - 0.25 - tilt.x * 0.55 + tilt.y * 0.2) * 5.0, 2.0));
    float v = 0.60 + 0.13 * (streak - 0.5) + 0.05 * grain + 0.22 * band + 0.10 * band2;
    float3 col = float3(v * 0.97, v * 0.985, v * 1.02);
    return half4(half3(col), 1.0);
}

/// 빛 훑기 — 비스듬한 빛줄기 한 줄이 왼쪽에서 오른쪽으로 지나간다. `progress` 0...1, 그 밖이면 아무것도 없다.
/// 그려진 자리에만 비친다.
[[ stitchable ]] half4 leeoShine(float2 position, half4 color, float2 size, float progress) {
    if (progress < 0.0 || progress > 1.0) { return color; }
    float span = size.x + size.y * 0.5;
    float x = (position.x + (size.y - position.y) * 0.5) / span;
    float d = x - (progress * 1.5 - 0.25);
    float wide = exp(-d * d / (2.0 * 0.075 * 0.075));
    float core = exp(-d * d / (2.0 * 0.018 * 0.018));
    float add = wide * 0.28 + core * 0.38;
    return half4(color.rgb + half3(add) * color.a, color.a);
}

#ifndef __ENVIRONMENT_WATCH_OS_VERSION_MIN_REQUIRED__
/// 비 오는 날의 유리. `layerEffect` 로 입힌다 — 뒤 화면은 젖은 유리 너머처럼 뭉개지고,
/// 방울 안에는 뒤 풍경이 작게 뒤집혀 또렷이 맺힌다.
[[ stitchable ]] half4 leeoRainOnGlass(float2 position, SwiftUI::Layer layer, float2 size, float time, float amount) {
    float2 uv = position / size.y;
    float4 drops = leeoSlidingDrops(uv, size.y, time, 6.0, amount);
    float4 more = leeoSlidingDrops(uv + float2(3.7, 1.3), size.y, time * 1.2, 13.0, amount);
    drops += more * (1.0 - drops.z);
    float4 beads = leeoBeads(uv, size.y, time, 20.0, amount) + leeoBeads(uv + 0.37, size.y, time, 46.0, amount);
    drops += beads * (1.0 - saturate(drops.z));
    float wet = saturate(drops.z);

    float2 lo = float2(0.5, 0.5);
    float2 hi = size - 0.5;
    half4 sharp = layer.sample(clamp(position - drops.xy, lo, hi));

    // 젖은 유리 너머 — 고르게 뭉갠다
    float mist = min(size.y * 0.022, 14.0) * (0.35 + 0.65 * amount);
    half4 blur = half4(0.0);
    for (int i = 0; i < 16; i++) {
        float ang = float(i) * 2.39996;
        float rad = mist * sqrt((float(i) + 0.5) / 16.0);
        blur += layer.sample(clamp(position + float2(cos(ang), sin(ang)) * rad, lo, hi));
    }
    blur /= 16.0;
    blur.rgb = mix(blur.rgb, half3(0.78, 0.82, 0.86) * blur.a, half(0.10 * amount));

    half4 result = mix(blur, sharp, half(wet));
    result.rgb = result.rgb * half(1.0 + min(drops.w, 0.0)) + half3(result.a) * half(max(drops.w, 0.0));
    return result;
}

// MARK: - 성에

/// 가장자리부터 얼어 들어오는 성에. 언 자리는 뒤가 뿌옇고 얼음 결정이 비친다.
[[ stitchable ]] half4 leeoFrost(float2 position, SwiftUI::Layer layer, float2 size, float time, float amount) {
    float2 uv = position / size;
    float e = min(min(uv.x, 1.0 - uv.x) * size.x, min(uv.y, 1.0 - uv.y) * size.y) / min(size.x, size.y);
    float2 q = position / size.y;
    float n = leeoFbm(q * 6.0);
    float reach = amount * 0.42;
    float ice = smoothstep(reach, reach * 0.2, e + (n - 0.5) * 0.3) * 0.9;
    float crystal = 1.0 - abs(2.0 * leeoFbm(q * 26.0 + n * 3.0) - 1.0);
    float glint = 0.9 + 0.1 * sin(time * 1.2 + n * 30.0);

    float2 lo = float2(0.5, 0.5);
    float2 hi = size - 0.5;
    half4 sharp = layer.sample(position);
    half4 blur = sharp;
    float rad = 7.0 * ice;
    for (int i = 0; i < 8; i++) {
        float ang = float(i) * 0.7854 + 0.3;
        blur += layer.sample(clamp(position + float2(cos(ang), sin(ang)) * rad * (i % 2 == 0 ? 1.0 : 0.5), lo, hi));
    }
    blur /= 9.0;
    // 그림이 있는 자리에만 언다 — 흐림이 둥근 모서리나 뷰 밖으로 번지지 않게 원래 투명도를 지킨다
    half3 through = blur.rgb / max(blur.a, 0.001h);
    half3 frost = mix(through, half3(0.90, 0.95, 1.0), half(saturate(0.30 + 0.30 * pow(crystal, 3.0) * glint)));
    half4 frozen = half4(frost * sharp.a, sharp.a);
    return mix(sharp, frozen, half(ice));
}
// MARK: - 스티커 떼어 내기

/// 스티커가 한 모서리부터 말려 올라가며 떨어진다. `progress` 0 = 붙어 있음, 1 = 다 떼어짐.
/// 떼어진 쪽은 원통에 감기듯 말리고(위에서 보면 흰 뒷면), 그 끝은 아직 붙은 쪽 위로 넘어와 덮는다.
[[ stitchable ]] half4 leeoPeel(float2 position, SwiftUI::Layer layer, float2 size, float progress, float2 corner) {
    if (progress <= 0.0005) { return layer.sample(position); }
    float2 c = corner * size;
    float2 toCorner = c - (size - c);
    float2 e = length(toCorner) < 1.0 ? float2(0.7071, 0.7071) : normalize(toCorner);
    float reach = abs(e.x) * size.x + abs(e.y) * size.y;
    float r = min(size.x, size.y) * 0.10;
    float f = progress * (reach + r * 1.2);
    float u = f - dot(c - position, e);          // 접힌 줄에서 떼어진 쪽으로 잰 거리

    half4 here = layer.sample(position);
    const float pi = 3.14159265;

    if (u < 0.0) {
        // 아직 붙은 쪽. 말린 끝이 넘어와 덮은 자리에는 뒷면이 보인다.
        float2 ps = position + e * (pi * r - 2.0 * u);
        half4 flap = half4(0.0);
        if (ps.x >= 0.0 && ps.y >= 0.0 && ps.x <= size.x && ps.y <= size.y) { flap = layer.sample(ps); }
        float shade = 0.42 * exp(u / (r * 1.3));
        half4 base = half4(here.rgb * half(1.0 - shade), here.a);
        float paper = 0.95 - 0.10 * exp(u / (r * 0.8));
        half4 back = half4(half3(paper * 0.99, paper * 0.99, paper) * flap.a, flap.a);
        return back + base * (1.0 - flap.a);
    }
    if (u <= r) {
        // 말려 올라간 둥근 등. 위쪽 면(뒷면)이 먼저 보이고, 없으면 안쪽 면(앞면)이 비친다.
        float t = asin(u / r);
        float2 pTop = position + e * (r * (pi - t) - u);
        float2 pLow = position + e * (r * t - u);
        half4 top = half4(0.0);
        half4 low = half4(0.0);
        if (pTop.x >= 0.0 && pTop.y >= 0.0 && pTop.x <= size.x && pTop.y <= size.y) { top = layer.sample(pTop); }
        if (pLow.x >= 0.0 && pLow.y >= 0.0 && pLow.x <= size.x && pLow.y <= size.y) { low = layer.sample(pLow); }
        float facing = cos(t);
        float paper = 0.58 + 0.40 * facing + 0.10 * pow(facing, 12.0);
        half4 back = half4(half3(paper * 0.99, paper * 0.99, paper) * top.a, top.a);
        half4 inner = half4(low.rgb * half(0.35 + 0.30 * facing), low.a);
        return back + inner * (1.0 - top.a);
    }
    // 다 떼어진 자리. 말린 등이 드리운 그림자만 남는다.
    float shadow = 0.30 * exp(-(u - r) / (r * 0.7)) * float(here.a);
    return half4(0.0, 0.0, 0.0, half(shadow));
}

#endif
