#pragma once

#include "builto/foundation/units.hpp"

#include <cstdint>

namespace builto::worldgen {

/// Номер алгоритма генерации. Хранится в мире: старые миры открываются своим алгоритмом.
/// Любое изменение высот - это новый номер, а не правка старого.
enum class GeneratorVersion : std::uint16_t { kHills = 1, kPlains = 2 };

/// Плоская равнина на высоте 40 метров, на ней широкие пологие холмы до 8 метров. Ям и мелких
/// неровностей нет: дно мира на высоте 0, ниже равнины нетронутой поверхности не бывает.
/// Считает только в целых числах, поэтому результат одинаков на любом устройстве.
class HillsGenerator {
public:
    static constexpr GeneratorVersion kVersion = GeneratorVersion::kPlains;
    static constexpr FineHeight kMinHeight = 40 * kFinePerMetre;
    static constexpr FineHeight kMaxHeight = 48 * kFinePerMetre;

    explicit HillsGenerator(std::uint64_t seed) noexcept;

    [[nodiscard]] std::uint64_t seed() const noexcept { return seed_; }

    /// Высота поверхности над дном в точке (x, z).
    [[nodiscard]] FineHeight height(Coord x, Coord z) const noexcept;

    /// Короткий отпечаток мира: совпал на двух устройствах - миры одинаковы.
    [[nodiscard]] std::uint32_t fingerprint() const noexcept;

private:
    std::uint64_t seed_;
    std::uint64_t noise_seed_;
    Coord offset_x_;
    Coord offset_z_;
};

} // namespace builto::worldgen
