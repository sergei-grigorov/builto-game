#include "builto/look/dab_texture.hpp"

#include <doctest/doctest.h>

#include <map>
#include <utility>

using builto::look::DabTexture;

TEST_CASE("Мазки: соседние точки показывают на общую середину, края текстуры сходятся") {
    constexpr int kSize = 128;
    constexpr int kCells = 8;
    const auto pixels = DabTexture::make(kSize, kCells);
    // 128, 64, ... 1.
    REQUIRE(pixels.size() == std::size_t{21845} * 4);

    // Середина мазка, на которую показывает точка, в долях 1/8 точки и с заворотом по краям.
    const auto centre = [&](int column, int row) {
        const std::size_t at = static_cast<std::size_t>((row * kSize + column) * 4);
        const auto resolve = [&](int place, int byte) {
            const float shift = static_cast<float>(byte - 128) / 256 / DabTexture::kOffsetScale;
            const float share = (static_cast<float>(place) + 0.5F) / kSize + shift;
            return static_cast<int>((share + 1) * 64) % 64;
        };
        return std::pair{resolve(column, pixels[at]), resolve(row, pixels[at + 1])};
    };
    std::map<std::pair<int, int>, int> sizes;
    int same_across_edge = 0;
    for (int row = 0; row < kSize; ++row) {
        for (int column = 0; column < kSize; ++column) {
            ++sizes[centre(column, row)];
        }
        const std::size_t left = static_cast<std::size_t>(row * kSize * 4);
        const std::size_t right = left + std::size_t{kSize - 1} * 4;
        same_across_edge += pixels[left + 2] == pixels[right + 2] ? 1 : 0;
    }
    // Мазков столько, сколько задумано, а не по одному на точку.
    CHECK(sizes.size() < 400);
    // Большинство мазков на левом краю продолжаются с правого.
    CHECK(same_across_edge > kSize * 3 / 4);
}
