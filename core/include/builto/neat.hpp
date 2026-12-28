#pragma once
#include <cstdint>
#include <vector>

namespace builto {

/// Те же треугольники, но соседние - подряд. Видеочип помнит полтора-два десятка последних вершин:
/// общую он тогда считает один раз, а не заново на каждый треугольник. Меняется только порядок
/// троек: сами тройки, их начало и обход, номера вершин и вершины - прежние. count - сколько
/// вершин.
[[nodiscard]] std::vector<std::int32_t> neat(const std::vector<std::int32_t>& idx,
                                             std::size_t count);

} // namespace builto
