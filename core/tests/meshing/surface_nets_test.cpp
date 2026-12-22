#include "builto/meshing/surface_nets.hpp"

#include <doctest/doctest.h>

#include <algorithm>
#include <cmath>
#include <map>

using builto::Vec3f;
using namespace builto::meshing;

namespace {

/// Шар земли в воздухе или, если inside, пустота в земле.
DensityGrid ball(int size, float radius, bool inside) {
    DensityGrid grid;
    grid.reset(size, size, size);
    const float centre = static_cast<float>(size - 1) / 2;
    for (int x = 0; x < size; ++x) {
        for (int y = 0; y < size; ++y) {
            for (int z = 0; z < size; ++z) {
                const float distance =
                    std::hypot(static_cast<float>(x) - centre, static_cast<float>(y) - centre,
                               static_cast<float>(z) - centre);
                const float density = (radius - distance) * 1000 * (inside ? -1.0F : 1.0F);
                grid.at(x, y, z) = static_cast<DensityGrid::Value>(density);
            }
        }
    }
    return grid;
}

void check_closed_ball(bool inside) {
    constexpr int kSize = 20;
    constexpr float kRadius = 6.3F;
    Mesh mesh;
    SurfaceNets().build(ball(kSize, kRadius, inside), 1.0F, mesh);
    REQUIRE_FALSE(mesh.indices.empty());

    const float middle = static_cast<float>(kSize - 1) / 2;
    const Vec3f centre{middle - 1, middle, middle - 1};
    for (std::size_t i = 0; i < mesh.positions.size(); ++i) {
        const Vec3f arm = mesh.positions[i] - centre;
        CHECK(length(arm) == doctest::Approx(kRadius).epsilon(0.03));
        CHECK(dot(normalized(arm), mesh.normals[i]) * (inside ? -1.0F : 1.0F) > 0.98F);
    }

    std::map<std::pair<std::uint32_t, std::uint32_t>, int> edges;
    for (std::size_t i = 0; i < mesh.indices.size(); i += 3) {
        const std::uint32_t a = mesh.indices[i];
        const std::uint32_t b = mesh.indices[i + 1];
        const std::uint32_t c = mesh.indices[i + 2];
        const Vec3f face =
            cross(mesh.positions[c] - mesh.positions[a], mesh.positions[b] - mesh.positions[a]);
        CHECK(dot(face, mesh.normals[a]) > 0);
        ++edges[{a, b}];
        ++edges[{b, c}];
        ++edges[{c, a}];
    }
    // Замкнутая поверхность: у каждого ребра ровно один сосед со встречным обходом.
    for (const auto& [edge, count] : edges) {
        CHECK(count == 1);
        CHECK(edges.count({edge.second, edge.first}) == 1);
    }
}

} // namespace

TEST_CASE("Шар земли - замкнутая поверхность нормалями наружу") {
    check_closed_ball(false);
}

TEST_CASE("Пустота в земле - та же поверхность нормалями внутрь") {
    check_closed_ball(true);
}

TEST_CASE("Пустая сетка не даёт поверхности") {
    DensityGrid grid;
    grid.reset(4, 4, 4);
    Mesh mesh;
    SurfaceNets().build(grid, 1.0F, mesh);
    CHECK(mesh.positions.empty());
    CHECK(mesh.indices.empty());
}
