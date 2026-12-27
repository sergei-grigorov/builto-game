#pragma once
#include <array>
#include <cstdint>

namespace builto {

/// Хэш целых координат: одно и то же число при одном сиде на любом устройстве.
inline std::uint32_t hash3(std::int32_t x, std::int32_t y, std::int32_t z, std::uint32_t seed) {
    std::uint32_t h = seed ^ (static_cast<std::uint32_t>(x) * 0x9E3779B1U) ^
                      (static_cast<std::uint32_t>(y) * 0x85EBCA77U) ^
                      (static_cast<std::uint32_t>(z) * 0xC2B2AE3DU);
    h = (h ^ (h >> 15U)) * 0x2C1B3C6DU;
    h = (h ^ (h >> 12U)) * 0x297A2D39U;
    return h ^ (h >> 15U);
}
inline float hash01(std::int32_t x, std::int32_t y, std::int32_t z, std::uint32_t seed) {
    return static_cast<float>(hash3(x, y, z, seed) & 0xFFFFFFU) / 16777216.0F;
}
/// Градиентный шум, примерно -1..1.
float noise2(float x, float y, std::uint32_t seed);
float noise3(float x, float y, float z, std::uint32_t seed);
float fbm2(float x, float y, int octaves, std::uint32_t seed);

/// Тот же noise3 вдоль отвесной линии: соседние точки столбца делят углы клетки, и хэши их
/// считаются один раз.
class NoiseLine {
public:
    NoiseLine(float x, float z, std::uint32_t seed);
    [[nodiscard]] float at(float y);

private:
    std::int32_t ix_, iy_ = 0, iz_;
    std::uint32_t seed_;
    float u_, w_, su_, sw_;
    bool known_ = false;
    std::array<std::uint32_t, 8> h_{};
};

inline float clamp01(float v) {
    return v < 0 ? 0 : v > 1 ? 1 : v;
}
inline float lerp(float a, float b, float t) {
    return a + (b - a) * t;
}
inline float smooth(float a, float b, float v) {
    const float t = clamp01((v - a) / (b - a));
    return t * t * (3 - 2 * t);
}

} // namespace builto
