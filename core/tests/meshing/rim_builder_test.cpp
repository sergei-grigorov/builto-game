#include "builto/meshing/tile_mesher.hpp"
#include "builto/world/world.hpp"

#include <doctest/doctest.h>

#include <algorithm>
#include <cmath>

using namespace builto;
using namespace builto::terrain;

namespace {

meshing::TileMesh tile_of(const world::World& world, std::int64_t x, std::int64_t z) {
    meshing::TileMesher mesher;
    meshing::TileMesh tile;
    const TileKey key{0, x, z};
    mesher.build(world.terrain().snapshot(meshing::TileMesher::reach(key)), key, tile);
    return tile;
}

/// Яма поперёк границы тайлов x = 8.
void dig_across(world::World& world) {
    for (int layer = 0; layer < 5; ++layer) {
        for (const double x : {7.0, 7.6, 8.2, 8.8}) {
            const double ground = world.field().natural_surface(x, 4);
            const Hit hit = cast_ray(world.field(), {x, ground + 1, 4}, {0, -1, 0}, 5);
            if (hit.position.y > ground - 1) {
                world.apply(commands::Dig{{static_cast<Coord>(x * 256),
                                           static_cast<Coord>(hit.position.y * 256), metres(4)},
                                          {metres(3), static_cast<Coord>(ground * 256), metres(4)},
                                          commands::Cut::Pit});
            }
        }
    }
}

} // namespace

TEST_CASE("Вдоль края ямы свисает дёрн, и на стыке тайлов он не рвётся") {
    world::World world(1);
    dig_across(world);
    const meshing::TileMesh left = tile_of(world, 0, 0);
    const meshing::TileMesh right = tile_of(world, 1, 0);
    REQUIRE(left.turf.mesh.positions.size() > 100);
    REQUIRE(right.turf.mesh.positions.size() > 100);
    CHECK(left.turf.uv.size() == left.turf.mesh.positions.size());

    const auto height = [](const meshing::TileMesh& tile, Vec3f p) {
        return static_cast<double>(tile.origin_y) / 256 + p.y;
    };
    int joined = 0;
    int border = 0;
    for (std::size_t i = 0; i < left.turf.mesh.positions.size(); ++i) {
        const Vec3f a = left.turf.mesh.positions[i];
        // Дёрн лежит у поверхности: не выше травы и не ниже полуметра.
        const double surface = world.field().natural_surface(a.x, a.z);
        CHECK(height(left, a) < surface + 0.05);
        CHECK(height(left, a) > surface - 0.62);
        if (std::abs(a.x - 8) > 0.15F || left.turf.uv[i].y > 0.05F) {
            continue;
        }
        const bool match = std::any_of(
            right.turf.mesh.positions.begin(), right.turf.mesh.positions.end(), [&](Vec3f b) {
                return std::hypot(a.x - (b.x + 8), a.z - b.z, height(left, a) - height(right, b)) <
                       0.002;
            });
        joined += match ? 1 : 0;
        ++border;
    }
    CHECK(border >= 2);
    CHECK(joined >= 2); // Яма пересекает границу дважды.
}

TEST_CASE("Куча слеплена из пластов: не ниже насыпанного, и на стыке тайлов сходится") {
    world::World world(1);
    CHECK(tile_of(world, 0, 0).turf.mesh.indices.empty());
    CHECK(tile_of(world, 0, 0).mounds.mesh.indices.empty());
    // Куча ровно на границе тайлов x = 8.
    const double ground = world.field().natural_surface(8, 4);
    const Point place{metres(8), static_cast<Coord>((ground + 0.5) * 256), metres(4)};
    world.apply(commands::Pour{place, place, 3 * kFillPerCubicMetre});
    for (int i = 0; i < 400 && !world.resting(); ++i) {
        world.tick();
    }
    const meshing::TileMesh left = tile_of(world, 0, 0);
    const meshing::TileMesh right = tile_of(world, 1, 0);
    CHECK(left.turf.mesh.indices.empty());
    REQUIRE(left.mounds.mesh.indices.size() > 300);
    REQUIRE(right.mounds.mesh.indices.size() > 300);
    const auto height = [](const meshing::TileMesh& tile, Vec3f p) {
        return static_cast<double>(tile.origin_y) / 256 + p.y;
    };
    double highest = 0;
    int joined = 0;
    int border = 0;
    for (std::size_t i = 0; i < left.mounds.mesh.positions.size(); ++i) {
        const Vec3f a = left.mounds.mesh.positions[i];
        CHECK(std::abs(length(left.mounds.mesh.normals[i]) - 1) < 0.01F);
        highest = std::max(highest, height(left, a) - ground);
        if (std::abs(a.x - 8) > 0.001F || left.mounds.uv[i].x > 1) {
            continue;
        }
        ++border;
        joined +=
            std::any_of(right.mounds.mesh.positions.begin(), right.mounds.mesh.positions.end(),
                        [&](Vec3f b) {
                            return std::hypot(b.x, a.z - b.z, height(left, a) - height(right, b)) <
                                   0.002;
                        })
                ? 1
                : 0;
    }
    CHECK(highest > 0.7);
    CHECK(highest < 1.8);
    CHECK(border > 10);
    CHECK(joined == border);
    // Сама земля под кучей остаётся ровной: горку показывает лепка.
    for (const Vec3f& vertex : left.mesh.positions) {
        CHECK(height(left, vertex) < world.field().natural_surface(vertex.x, vertex.z) + 0.03);
    }
}
