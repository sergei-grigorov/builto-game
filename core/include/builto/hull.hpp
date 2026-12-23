#pragma once
#include "builto/structure.hpp"

namespace builto {

/// Столбик корпуса: от дна floor вверх сухо, пока вода снаружи ниже spill.
struct HullColumn {
    float x, z, floor, spill, area;
};

struct Hull {
    std::vector<HullColumn> columns;
    float volume = 0; // сколько воды вмещает до борта, м3
};

/// Где в судне сухо. Дыра в обшивке опускает уровень, с которого внутрь пойдёт вода.
[[nodiscard]] Hull scan_hull(const std::vector<Part>& parts, float cell);

} // namespace builto
