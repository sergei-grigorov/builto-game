#include "builto/meshing/tile_mesher.hpp"
#include "builto/world/world.hpp"

#include <doctest/doctest.h>

#include <algorithm>
#include <cmath>

using namespace builto;
using namespace builto::terrain;

TEST_CASE("На насыпи и утрамбованной земле нет травы, даже у края") {
    world::World world(1);
    const double ground = world.field().natural_surface(4, 4);
    const Point place{metres(4), static_cast<Coord>((ground + 0.5) * 256), metres(4)};
    world.apply(commands::Pour{place, place, 2 * kFillPerCubicMetre});
    const auto raised_grass = [&] {
        meshing::TileMesher mesher;
        meshing::TileMesh tile;
        const TileKey key{0, 0, 0};
        mesher.build(world.terrain().snapshot(meshing::TileMesher::reach(key)), key, tile);
        int raised = 0;
        int grass = 0;
        for (const meshing::Paint& paint : tile.paint) {
            if (paint.depth < -0.03F) {
                ++raised;
                grass += std::max(paint.loose, paint.made) < 0.26F ? 1 : 0;
            }
        }
        CHECK(raised > 20);
        return grass;
    };
    for (int i = 0; i < 400 && !world.resting(); ++i) {
        world.tick();
    }
    CHECK(raised_grass() == 0);
    for (int i = 0; i < 3; ++i) {
        world.apply(commands::Stomp{place});
    }
    CHECK_FALSE(world.loose_at(place));
    CHECK(raised_grass() == 0);
}

TEST_CASE("У края ямы на границе тайлов ничего не торчит") {
    // Яма ровно на стыке двух тайлов: каждая вершина должна лежать на поверхности.
    world::World world(1);
    const double ground = world.field().natural_surface(8, 4);
    for (int i = 0; i < 6; ++i) {
        const Hit hit = cast_ray(world.field(), {8.3, ground + 1, 4}, {0, -1, 0}, 5);
        REQUIRE(hit.found);
        world.apply(commands::Dig{
            {static_cast<Coord>(8.3 * 256), static_cast<Coord>(hit.position.y * 256), metres(4)},
            {metres(5), static_cast<Coord>(ground * 256), metres(4)},
            commands::Cut::Pit});
    }
    for (const std::int64_t x : {0, 1}) {
        meshing::TileMesher mesher;
        meshing::TileMesh tile;
        const TileKey key{0, x, 0};
        mesher.build(world.terrain().snapshot(meshing::TileMesher::reach(key)), key, tile);
        double farthest = 0;
        for (const Vec3f& vertex : tile.mesh.positions) {
            const Vec3d place{static_cast<double>(tile.origin_x) / 256 + vertex.x,
                              static_cast<double>(tile.origin_y) / 256 + vertex.y,
                              static_cast<double>(tile.origin_z) / 256 + vertex.z};
            if (std::abs(place.x - 8.3) < 1.6 && std::abs(place.z - 4) < 1.6) {
                farthest = std::max(farthest, std::abs(world.field().distance(place)));
            }
        }
        CHECK(farthest < 0.1);
    }
}
