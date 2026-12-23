#include "builto/worldgen/hills_generator.hpp"

#include <algorithm>
#include <array>

namespace builto::worldgen {
namespace {

constexpr int kFractionBits = 20;
constexpr std::int64_t kFractionOne = std::int64_t{1} << kFractionBits;

/// Ячейка шума: 256 метров. Холм от подножия до подножия выходит в сотню-другую метров.
constexpr int kWavelengthBits = 16;
constexpr FineHeight kPlainHeight = 40 * kFinePerMetre;
constexpr std::int64_t kHillHeight = 8 * kFinePerMetre;
/// Шум ниже первого числа - плоская равнина, выше второго - плоская макушка холма. Между ними
/// один плавный склон. Числа в 1/1024.
constexpr std::int64_t kHillFoot = 60;
constexpr std::int64_t kHillTop = 560;

struct Gradient {
    std::int32_t x;
    std::int32_t z;
};

// 16 направлений по кругу длиной 256.
constexpr std::array<Gradient, 16> kGradients{{
    {256, 0},
    {237, 98},
    {181, 181},
    {98, 237},
    {0, 256},
    {-98, 237},
    {-181, 181},
    {-237, 98},
    {-256, 0},
    {-237, -98},
    {-181, -181},
    {-98, -237},
    {0, -256},
    {98, -237},
    {181, -181},
    {237, -98},
}};
constexpr int kGradientBits = 8;

constexpr std::uint64_t mix(std::uint64_t value) noexcept {
    value ^= value >> 30;
    value *= 0xBF58476D1CE4E5B9ULL;
    value ^= value >> 27;
    value *= 0x94D049BB133111EBULL;
    value ^= value >> 31;
    return value;
}

constexpr std::uint64_t combine(std::uint64_t seed, std::int64_t value) noexcept {
    return mix(seed + 0x9E3779B97F4A7C15ULL + static_cast<std::uint64_t>(value));
}

/// Плавная кривая 6t^5 - 15t^4 + 10t^3: у шума нет изломов на границах ячеек.
constexpr std::int64_t fade(std::int64_t t) noexcept {
    const std::int64_t t3 = (((t * t) >> kFractionBits) * t) >> kFractionBits;
    const std::int64_t inner =
        ((t * (t * 6 - 15 * kFractionOne)) >> kFractionBits) + 10 * kFractionOne;
    return (t3 * inner) >> kFractionBits;
}

constexpr std::int64_t lerp(std::int64_t a, std::int64_t b, std::int64_t t) noexcept {
    return a + (((b - a) * t) >> kFractionBits);
}

/// Градиентный шум. Результат примерно от -1 до 1 в единицах 2^-(kFractionBits + kGradientBits).
std::int64_t gradient_noise(std::uint64_t seed, Coord x, Coord z, int wavelength_bits) noexcept {
    const std::int64_t cell_x = x >> wavelength_bits;
    const std::int64_t cell_z = z >> wavelength_bits;
    const std::int64_t cell_mask = (std::int64_t{1} << wavelength_bits) - 1;
    const std::int64_t tx = ((x & cell_mask) << kFractionBits) >> wavelength_bits;
    const std::int64_t tz = ((z & cell_mask) << kFractionBits) >> wavelength_bits;

    const auto corner = [&](std::int64_t dx, std::int64_t dz) noexcept {
        const std::uint64_t hash = combine(combine(seed, cell_x + dx), cell_z + dz);
        const Gradient gradient = kGradients[hash >> 60];
        return gradient.x * (tx - dx * kFractionOne) + gradient.z * (tz - dz * kFractionOne);
    };

    const std::int64_t u = fade(tx);
    const std::int64_t v = fade(tz);
    return lerp(lerp(corner(0, 0), corner(1, 0), u), lerp(corner(0, 1), corner(1, 1), u), v);
}

} // namespace

HillsGenerator::HillsGenerator(std::uint64_t seed) noexcept
    : seed_(seed), noise_seed_(combine(mix(seed ^ 0xB0117000ULL), 1)),
      offset_x_(static_cast<Coord>(combine(noise_seed_, 2) >> 40)),
      offset_z_(static_cast<Coord>(combine(noise_seed_, 3) >> 40)) {}

FineHeight HillsGenerator::height(Coord x, Coord z) const noexcept {
    // Поворот на угол с рациональными косинусом и синусом (4/5 и 3/5), чтобы сетка шума не
    // совпадала со сторонами мира.
    const std::int64_t noise =
        gradient_noise(noise_seed_, floor_div(4 * x - 3 * z, 5) + offset_x_,
                       floor_div(3 * x + 4 * z, 5) + offset_z_, kWavelengthBits);
    constexpr std::int64_t kUnit = std::int64_t{1} << (kFractionBits + kGradientBits - 10);
    const std::int64_t climb = std::clamp<std::int64_t>((noise - kHillFoot * kUnit) * kFractionOne /
                                                            ((kHillTop - kHillFoot) * kUnit),
                                                        0, kFractionOne);
    return static_cast<FineHeight>(kPlainHeight + ((fade(climb) * kHillHeight) >> kFractionBits));
}

std::uint32_t HillsGenerator::fingerprint() const noexcept {
    constexpr int kSamples = 64;
    constexpr Coord kStep = 1789; // Простое число: точки не попадают на узлы шума.
    std::uint64_t hash = combine(0, static_cast<std::int64_t>(kVersion));
    for (int i = -kSamples / 2; i < kSamples / 2; ++i) {
        for (int j = -kSamples / 2; j < kSamples / 2; ++j) {
            hash = combine(hash, height(i * kStep, j * kStep));
        }
    }
    return static_cast<std::uint32_t>(hash >> 32);
}

} // namespace builto::worldgen
