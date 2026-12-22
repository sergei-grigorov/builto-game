#include "builto/meshing/tile_mesher.hpp"
#include "builto/world/world.hpp"

#include <doctest/doctest.h>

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
    world.apply(commands::Tamp{place, metres(4)});
    CHECK(raised_grass() == 0);
}
