#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>

namespace builto::meshing {

/// Плотность в узлах прямоугольной сетки: больше нуля - земля, иначе воздух.
/// Величина - приблизительное расстояние до поверхности в 1/4096 метра.
class DensityGrid {
public:
    using Value = std::int16_t;
    static constexpr int kValuesPerMetre = 4096;

    /// Память между вызовами не освобождается: один объект служит многим тайлам.
    void reset(int size_x, int size_y, int size_z) {
        size_x_ = size_x;
        size_y_ = size_y;
        size_z_ = size_z;
        values_.resize(static_cast<std::size_t>(size_x) * static_cast<std::size_t>(size_y) *
                       static_cast<std::size_t>(size_z));
    }

    [[nodiscard]] int size_x() const noexcept { return size_x_; }
    [[nodiscard]] int size_y() const noexcept { return size_y_; }
    [[nodiscard]] int size_z() const noexcept { return size_z_; }

    [[nodiscard]] Value& at(int x, int y, int z) noexcept { return values_[index(x, y, z)]; }
    [[nodiscard]] Value at(int x, int y, int z) const noexcept { return values_[index(x, y, z)]; }

    /// Столбец по высоте лежит в памяти подряд.
    [[nodiscard]] Value* column(int x, int z) noexcept { return &values_[index(x, 0, z)]; }

private:
    [[nodiscard]] std::size_t index(int x, int y, int z) const noexcept {
        return (static_cast<std::size_t>(x) * static_cast<std::size_t>(size_z_) +
                static_cast<std::size_t>(z)) *
                   static_cast<std::size_t>(size_y_) +
               static_cast<std::size_t>(y);
    }

    int size_x_ = 0;
    int size_y_ = 0;
    int size_z_ = 0;
    std::vector<Value> values_;
};

} // namespace builto::meshing
