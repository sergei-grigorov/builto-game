#pragma once

#include <cstdint>

namespace builto {

/// Горизонтальная и вертикальная координата мира. Одна единица - 1/256 метра.
using Coord = std::int64_t;

inline constexpr int kCoordBits = 8;
inline constexpr Coord kUnitsPerMetre = Coord{1} << kCoordBits;

/// Высота с запасом точности для плавных нормалей. Одна единица - 1/65536 метра.
using FineHeight = std::int32_t;

inline constexpr int kFineBits = 16;
inline constexpr FineHeight kFinePerMetre = FineHeight{1} << kFineBits;

[[nodiscard]] constexpr Coord metres(std::int64_t value) noexcept {
    return value * kUnitsPerMetre;
}

/// Деление с округлением вниз, а не к нулю: нужно по обе стороны от начала координат.
[[nodiscard]] constexpr std::int64_t floor_div(std::int64_t value, std::int64_t divisor) noexcept {
    const std::int64_t quotient = value / divisor;
    return quotient - ((value % divisor != 0 && (value < 0) != (divisor < 0)) ? 1 : 0);
}

} // namespace builto
