#pragma once

#include "builto/foundation/units.hpp"

#include <compare>
#include <cstdint>

namespace builto::terrain {

/// Сторона вокселя на самом подробном уровне - 25 сантиметров.
inline constexpr Coord kVoxelSize = kUnitsPerMetre / 4;
/// Вокселей по стороне тайла. Одинаково на всех уровнях.
inline constexpr int kTileCells = 32;
/// Уровней подробности: воксель 0,25, 0,5, 1 и 2 метра.
inline constexpr int kLevelCount = 4;

/// Квадратный участок земли на всю высоту мира. Каждый следующий уровень вдвое крупнее.
struct TileKey {
    std::int32_t level = 0;
    std::int64_t x = 0;
    std::int64_t z = 0;

    friend constexpr auto operator<=>(const TileKey&, const TileKey&) = default;
};

[[nodiscard]] constexpr Coord voxel_size(int level) noexcept {
    return kVoxelSize << level;
}

[[nodiscard]] constexpr Coord tile_size(int level) noexcept {
    return voxel_size(level) * kTileCells;
}

/// Накрывают ли тайлы общий участок земли. Касание краями не считается.
[[nodiscard]] constexpr bool overlaps(const TileKey& a, const TileKey& b) noexcept {
    const Coord size_a = tile_size(a.level);
    const Coord size_b = tile_size(b.level);
    return a.x * size_a < (b.x + 1) * size_b && b.x * size_b < (a.x + 1) * size_a &&
           a.z * size_a < (b.z + 1) * size_b && b.z * size_b < (a.z + 1) * size_a;
}

} // namespace builto::terrain
