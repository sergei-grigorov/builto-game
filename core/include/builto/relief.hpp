#pragma once
#include "builto/world.hpp"

namespace builto {

/// Мелкая сетка для каменистой земли у самых ног: по ней шейдер поднимает булыжники по-настоящему.
/// Берутся треугольники с серединой в ящике [lo, hi), где есть камень; каждый делится на n * n.
[[nodiscard]] MeshData relief(const MeshData& m, Vec3 lo, Vec3 hi, int n);

/// В каких кубах со стороной cell у этой сетки есть каменистые треугольники.
[[nodiscard]] std::vector<ChunkKey> rocky_cells(const MeshData& m, float cell);

} // namespace builto
