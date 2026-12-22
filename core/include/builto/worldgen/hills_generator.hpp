#pragma once

#include "builto/foundation/units.hpp"

#include <array>
#include <cstdint>

namespace builto::worldgen {

/// Номер алгоритма генерации. Хранится в мире: старые миры открываются своим алгоритмом.
/// Любое изменение высот - это новый номер, а не правка старого.
enum class GeneratorVersion : std::uint16_t { kHills = 1 };

/// Лёгкие холмы: дно на высоте 0, поверхность 30-50 метров.
/// Считает только в целых числах, поэтому результат одинаков на любом устройстве.
class HillsGenerator {
public:
    static constexpr GeneratorVersion kVersion = GeneratorVersion::kHills;
    static constexpr FineHeight kMinHeight = 30 * kFinePerMetre;
    static constexpr FineHeight kMaxHeight = 50 * kFinePerMetre;

    explicit HillsGenerator(std::uint64_t seed) noexcept;

    [[nodiscard]] std::uint64_t seed() const noexcept { return seed_; }

    /// Высота поверхности над дном в точке (x, z).
    [[nodiscard]] FineHeight height(Coord x, Coord z) const noexcept;

    /// Короткий отпечаток мира: совпал на двух устройствах - миры одинаковы.
    [[nodiscard]] std::uint32_t fingerprint() const noexcept;

private:
    static constexpr std::size_t kLayerCount = 3;

    struct Layer {
        std::uint64_t seed;
        Coord offset_x;
        Coord offset_z;
    };

    std::uint64_t seed_;
    std::array<Layer, kLayerCount> layers_;
};

} // namespace builto::worldgen
