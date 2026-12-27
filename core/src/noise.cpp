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

NoiseLine::NoiseLine(float x, float z, std::uint32_t seed) : seed_(seed) {
    const float fx = std::floor(x), fz = std::floor(z);
    ix_ = static_cast<std::int32_t>(fx);
    iz_ = static_cast<std::int32_t>(fz);
    u_ = x - fx;
    w_ = z - fz;
    su_ = fade(u_);
    sw_ = fade(w_);
}

float NoiseLine::at(float y) {
    const float fy = std::floor(y);
    const auto iy = static_cast<std::int32_t>(fy);
    if (!known_ || iy != iy_) {
        known_ = true;
        iy_ = iy;
        for (std::size_t k = 0; k < h_.size(); ++k)
            h_[k] = hash3(ix_ + static_cast<std::int32_t>(k & 1U),
                          iy + static_cast<std::int32_t>((k >> 1U) & 1U),
                          iz_ + static_cast<std::int32_t>(k >> 2U), seed_);
    }
    const float v = y - fy, sv = fade(v);
    std::array<float, 2> r{};
    for (std::size_t k = 0; k < 2; ++k) {
        const float ww = w_ - static_cast<float>(k);
        const float a = grad3(h_[k * 4], u_, v, ww);
        const float b = grad3(h_[k * 4 + 1], u_ - 1, v, ww);
        const float c = grad3(h_[k * 4 + 2], u_, v - 1, ww);
        const float d = grad3(h_[k * 4 + 3], u_ - 1, v - 1, ww);
        r[k] = lerp(lerp(a, b, su_), lerp(c, d, su_), sv);
    }
    return lerp(r[0], r[1], sw_);
}

float noise3(float x, float y, float z, std::uint32_t seed) {
    return NoiseLine(x, z, seed).at(y);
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
