#pragma once

#include "builto/terrain/soil.hpp"

#include <cstdint>
#include <variant>

namespace builto::commands {

/// Удар: вынуть шар плотной земли. Вынутое падает рыхлой кучей на край ямы или к ногам.
struct Dig {
    terrain::Point centre;
    Coord radius = 0;
    terrain::Point feet; ///< Где стоит копающий: от этого зависит, куда отлетит земля.
};

/// Собрать рыхлую землю вокруг точки, не больше limit долей.
struct Collect {
    terrain::Point centre;
    Coord radius = 0;
    std::int64_t limit = 0;
};

/// Высыпать землю в точку.
struct Pour {
    terrain::Point place;
    std::int64_t amount = 0;
};

/// Утрамбовать рыхлую землю вокруг точки в плотную.
struct Tamp {
    terrain::Point centre;
    Coord radius = 0;
};

/// Всё, чем можно изменить мир. Других способов нет.
using Command = std::variant<Dig, Collect, Pour, Tamp>;

/// Чем закончилась команда, в долях ячейки (terrain::kFillPerCubicMetre на кубометр).
struct Outcome {
    std::int64_t moved = 0; ///< Вынуто, собрано, высыпано или утрамбовано.
    std::int64_t leftover = 0; ///< Вынуто, но в мире для неё не нашлось места.
};

} // namespace builto::commands
