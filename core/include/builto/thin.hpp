#pragma once
#include "builto/world.hpp"

namespace builto {

/// Прореженные сетки для дали: вершины те же, треугольников меньше. errors - допуск в метрах по
/// возрастанию. Край сетки и границы пород остаются на месте, поэтому между соседними кусками с
/// разной подробностью щелей нет.
[[nodiscard]] std::vector<std::vector<std::int32_t>> thin(const MeshData& m,
                                                          const std::vector<float>& errors);

} // namespace builto
