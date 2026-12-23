#pragma once

#include <cmath>

namespace builto {

/// Вектор для показа и движения персонажа. В расчёт мира не попадает.
template <typename T>
struct Vec3 {
    T x{};
    T y{};
    T z{};

    friend constexpr Vec3 operator+(Vec3 a, Vec3 b) noexcept {
        return {a.x + b.x, a.y + b.y, a.z + b.z};
    }
    friend constexpr Vec3 operator-(Vec3 a, Vec3 b) noexcept {
        return {a.x - b.x, a.y - b.y, a.z - b.z};
    }
    friend constexpr Vec3 operator*(Vec3 a, T k) noexcept { return {a.x * k, a.y * k, a.z * k}; }
    friend constexpr bool operator==(Vec3, Vec3) noexcept = default;
};

/// Точка на плоской карте или на рисунке.
struct Vec2f {
    float x = 0;
    float y = 0;
};

using Vec3f = Vec3<float>;
using Vec3d = Vec3<double>;

template <typename T>
[[nodiscard]] constexpr T dot(Vec3<T> a, Vec3<T> b) noexcept {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

template <typename T>
[[nodiscard]] constexpr Vec3<T> cross(Vec3<T> a, Vec3<T> b) noexcept {
    return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}

template <typename T>
[[nodiscard]] T length(Vec3<T> a) noexcept {
    return std::sqrt(dot(a, a));
}

/// Единичный вектор. Для нулевого возвращает направление вверх.
template <typename T>
[[nodiscard]] Vec3<T> normalized(Vec3<T> a) noexcept {
    const T size = length(a);
    return size > T{0} ? a * (T{1} / size) : Vec3<T>{T{0}, T{1}, T{0}};
}

} // namespace builto
