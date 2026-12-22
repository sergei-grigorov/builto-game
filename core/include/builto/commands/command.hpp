#pragma once

#include "builto/terrain/soil.hpp"

#include <cstdint>
#include <variant>

namespace builto::commands {

/// Какую форму оставляет удар. Соседние удары одной формы сливаются в гладкую полость.
enum class Cut : std::uint8_t {
    Pocket, ///< Круглая выемка: в потолке или высоко на стене.
    Pit,    ///< Яма с отвесными стенками и ровным дном.
    Passage, ///< Проход в рост: ровный пол на уровне ступней и округлый свод.
};

/// Удар: вынуть плотную землю. Вынутое летит комками на край ямы или к ногам.
struct Dig {
    terrain::Point target; ///< Точка на поверхности, куда пришёлся удар.
    terrain::Point feet; ///< Где стоит копающий: отсюда уровень пола и место для земли.
    Cut cut = Cut::Pocket;
    std::int32_t heading_x = 0; ///< Куда идёт проход, единичный вектор в 1/1024.
    std::int32_t heading_z = 0;
};

/// Собрать рыхлую землю вокруг точки, не больше limit долей.
struct Collect {
    terrain::Point centre;
    Coord radius = 0;
    std::int64_t limit = 0;
};

/// Бросить землю из мешка в точку.
struct Pour {
    terrain::Point from; ///< Откуда летят комки.
    terrain::Point place;
    std::int64_t amount = 0;
};

/// Приземлиться после прыжка. Несколько прыжков на одной насыпи утрамбовывают её целиком.
struct Stomp {
    terrain::Point feet;
};

/// Всё, чем можно изменить мир. Других способов нет.
using Command = std::variant<Dig, Collect, Pour, Stomp>;

/// Чем закончилась команда, в долях ячейки (terrain::kFillPerCubicMetre на кубометр).
struct Outcome {
    std::int64_t moved = 0; ///< Вынуто, собрано, высыпано или утрамбовано.
    int stomps_left = -1; ///< Сколько ещё прыжков до плотной земли. -1: под ногами не насыпь.
};

} // namespace builto::commands
