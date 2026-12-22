#pragma once

#include <cstdint>
#include <vector>

namespace builto::look {

/// Текстура мазков кисти: плотно уложенные внахлёст овалы. По краям сходится сама с собой.
///
/// В каждой точке хранится не цвет, а путь до середины своего мазка. Шейдер берёт оттенок из этой
/// середины, поэтому весь мазок одноцветный, а рисунок оттенков не повторяется вместе с текстурой.
///
/// Четыре байта на точку: сдвиг до середины по x и по y, случайное число мазка, 255.
/// Сдвиг - доля стороны текстуры, умноженная на kOffsetScale, с нулём в 128.
class DabTexture {
public:
    static constexpr int kOffsetScale = 4;

    /// size - сторона в точках, cells - мазков вдоль стороны.
    [[nodiscard]] static std::vector<std::uint8_t> make(int size, int cells);
};

} // namespace builto::look
