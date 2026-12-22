#include "builto/worldgen/hills_generator.hpp"

#include <algorithm>

namespace builto::worldgen {
namespace {

constexpr int kFractionBits = 15;
constexpr std::int64_t kFractionOne = std::int64_t{1} << kFractionBits;

struct LayerShape {
    int wavelength_bits;    ///< Размер ячейки шума: 2^bits единиц Coord.
    std::int64_t amplitude; ///< Размах слоя в единицах FineHeight.
};

// От широких холмов к мелким неровностям: 128, 64 и 32 метра. Шум не выходит за 0,71, поэтому
// сумма слоёв всегда меньше 10 метров и холмы не срезаются на пределах высоты.
constexpr std::array<LayerShape, 3> kShapes{{
    {15, 10 * kFinePerMetre},
    {14, 3 * kFinePerMetre},
    {13, 1 * kFinePerMetre},
}};

constexpr FineHeight kBaseHeight = 40 * kFinePerMetre;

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

HillsGenerator::HillsGenerator(std::uint64_t seed) noexcept : seed_(seed), layers_{} {
    static_assert(kShapes.size() == kLayerCount);
    std::uint64_t state = mix(seed ^ 0xB0117000ULL);
    for (Layer& layer : layers_) {
        state = combine(state, 1);
        layer.seed = state;
        layer.offset_x = static_cast<Coord>(combine(state, 2) >> 40);
        layer.offset_z = static_cast<Coord>(combine(state, 3) >> 40);
    }
}

FineHeight HillsGenerator::height(Coord x, Coord z) const noexcept {
    std::int64_t sum = kBaseHeight;
    for (std::size_t i = 0; i < kLayerCount; ++i) {
        const std::int64_t noise =
            gradient_noise(layers_[i].seed, x + layers_[i].offset_x, z + layers_[i].offset_z,
                           kShapes[i].wavelength_bits);
        sum += (noise * kShapes[i].amplitude) >> (kFractionBits + kGradientBits);
        // Поворот на угол с рациональными косинусом и синусом (4/5 и 3/5), чтобы ячейки слоёв
        // не совпадали и в рельефе не проступала сетка.
        const Coord rotated_x = floor_div(4 * x - 3 * z, 5);
        z = floor_div(3 * x + 4 * z, 5);
        x = rotated_x;
    }
    return static_cast<FineHeight>(
        std::clamp<std::int64_t>(sum, HillsGenerator::kMinHeight, HillsGenerator::kMaxHeight));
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
