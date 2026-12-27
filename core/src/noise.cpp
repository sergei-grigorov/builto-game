#include "builto/noise.hpp"

#include <cmath>

namespace builto {
namespace {

inline float fade(float t) {
    return t * t * t * (t * (t * 6 - 15) + 10);
}

inline float grad2(std::uint32_t h, float x, float y) {
    static constexpr float D = 0.70710678F;
    switch (h & 7U) {
    case 0:
        return x;
    case 1:
        return -x;
    case 2:
        return y;
    case 3:
        return -y;
    case 4:
        return D * (x + y);
    case 5:
        return D * (x - y);
    case 6:
        return D * (-x + y);
    default:
        return D * (-x - y);
    }
}
inline float grad3(std::uint32_t h, float x, float y, float z) {
    h &= 15U;
    const float u = h < 8 ? x : y;
    const float v = h < 4 ? y : (h == 12 || h == 14 ? x : z);
    return ((h & 1U) ? -u : u) + ((h & 2U) ? -v : v);
}

} // namespace

float noise2(float x, float y, std::uint32_t seed) {
    const float fx = std::floor(x), fy = std::floor(y);
    const auto ix = static_cast<std::int32_t>(fx), iy = static_cast<std::int32_t>(fy);
    const float u = x - fx, v = y - fy, su = fade(u), sv = fade(v);
    const float a = grad2(hash3(ix, iy, 0, seed), u, v);
    const float b = grad2(hash3(ix + 1, iy, 0, seed), u - 1, v);
    const float c = grad2(hash3(ix, iy + 1, 0, seed), u, v - 1);
    const float d = grad2(hash3(ix + 1, iy + 1, 0, seed), u - 1, v - 1);
    return 1.5F * lerp(lerp(a, b, su), lerp(c, d, su), sv);
}

float noise3(float x, float y, float z, std::uint32_t seed) {
    const float fx = std::floor(x), fy = std::floor(y), fz = std::floor(z);
    const auto ix = static_cast<std::int32_t>(fx), iy = static_cast<std::int32_t>(fy),
               iz = static_cast<std::int32_t>(fz);
    const float u = x - fx, v = y - fy, w = z - fz, su = fade(u), sv = fade(v), sw = fade(w);
    float r[2];
    for (int k = 0; k < 2; ++k) {
        const float ww = w - static_cast<float>(k);
        const float a = grad3(hash3(ix, iy, iz + k, seed), u, v, ww);
        const float b = grad3(hash3(ix + 1, iy, iz + k, seed), u - 1, v, ww);
        const float c = grad3(hash3(ix, iy + 1, iz + k, seed), u, v - 1, ww);
        const float d = grad3(hash3(ix + 1, iy + 1, iz + k, seed), u - 1, v - 1, ww);
        r[k] = lerp(lerp(a, b, su), lerp(c, d, su), sv);
    }
    return lerp(r[0], r[1], sw);
}

float fbm2(float x, float y, int octaves, std::uint32_t seed) {
    float sum = 0, amp = 0.5F, norm = 0;
    for (int i = 0; i < octaves; ++i) {
        sum += amp * noise2(x, y, seed + static_cast<std::uint32_t>(i) * 101U);
        norm += amp;
        amp *= 0.5F;
        x = x * 2.03F + 17.3F;
        y = y * 2.03F - 9.1F;
    }
    return sum / norm;
}

} // namespace builto
