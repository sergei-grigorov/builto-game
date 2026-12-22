#pragma once

#include "builto/terrain/tile.hpp"

#include <algorithm>
#include <compare>
#include <cstddef>
#include <cstdint>
#include <functional>

namespace builto::terrain {

/// Узел мировой сетки с шагом в воксель. Вокруг узла - его ячейка объёмом в один воксель.
struct Node {
    std::int64_t x = 0;
    std::int64_t y = 0;
    std::int64_t z = 0;

    friend constexpr auto operator<=>(const Node&, const Node&) = default;
    friend constexpr Node operator+(Node a, Node b) noexcept {
        return {a.x + b.x, a.y + b.y, a.z + b.z};
    }
};

/// Точка мира в единицах Coord: в них приходят команды игрока.
struct Point {
    Coord x = 0;
    Coord y = 0;
    Coord z = 0;
};

[[nodiscard]] constexpr Node nearest_node(Point p) noexcept {
    return {floor_div(p.x + kVoxelSize / 2, kVoxelSize),
            floor_div(p.y + kVoxelSize / 2, kVoxelSize),
            floor_div(p.z + kVoxelSize / 2, kVoxelSize)};
}

/// Прямоугольный кусок сетки, обе границы включены.
struct NodeBox {
    Node min;
    Node max;

    [[nodiscard]] static constexpr NodeBox around(Node node, std::int64_t reach) noexcept {
        return {{node.x - reach, node.y - reach, node.z - reach},
                {node.x + reach, node.y + reach, node.z + reach}};
    }
    constexpr void include(Node node) noexcept {
        min = {std::min(min.x, node.x), std::min(min.y, node.y), std::min(min.z, node.z)};
        max = {std::max(max.x, node.x), std::max(max.y, node.y), std::max(max.z, node.z)};
    }
};

/// Плотность: расстояние до поверхности в 1/4096 метра, внутри земли положительное.
using Density = std::int16_t;
inline constexpr int kDensityPerMetre = 4096;
inline constexpr int kDensityPerVoxel = kDensityPerMetre / 4;

/// Количество земли в ячейке. Полная ячейка - 256 долей, это 1/64 кубометра.
using Fill = std::int32_t;
inline constexpr Fill kFullCell = 256;
inline constexpr std::int64_t kFillPerCubicMetre = std::int64_t{kFullCell} * 64;

/// Сколько земли в ячейке, если поверхность проходит на таком расстоянии от её узла.
[[nodiscard]] constexpr Fill fill_of(Density density) noexcept {
    constexpr int kHalf = kDensityPerVoxel / 2;
    return std::clamp(density + kHalf, 0, kDensityPerVoxel) / (kDensityPerVoxel / kFullCell);
}

/// Обратное преобразование: fill_of(density_of(f)) == f. На нём держится сохранение объёма.
[[nodiscard]] constexpr Density density_of(Fill fill) noexcept {
    return static_cast<Density>((fill - kFullCell / 2) * (kDensityPerVoxel / kFullCell));
}

} // namespace builto::terrain

template <>
struct std::hash<builto::terrain::Node> {
    [[nodiscard]] std::size_t operator()(const builto::terrain::Node& node) const noexcept {
        std::uint64_t value = static_cast<std::uint64_t>(node.x) * 0x9E3779B97F4A7C15ULL;
        value =
            (value ^ (value >> 32)) + static_cast<std::uint64_t>(node.y) * 0xBF58476D1CE4E5B9ULL;
        value =
            (value ^ (value >> 32)) + static_cast<std::uint64_t>(node.z) * 0x94D049BB133111EBULL;
        return static_cast<std::size_t>(value ^ (value >> 29));
    }
};
