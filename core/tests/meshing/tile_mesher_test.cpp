#include "builto/meshing/tile_mesher.hpp"

#include <doctest/doctest.h>

#include <algorithm>
#include <cmath>
#include <set>

using builto::Coord;
using builto::Vec3f;
using builto::worldgen::HillsGenerator;
using namespace builto;

namespace {

double surface_height(const HillsGenerator& generator, double x, double z) {
    return generator.height(static_cast<Coord>(std::floor(x * kUnitsPerMetre)),
                            static_cast<Coord>(std::floor(z * kUnitsPerMetre))) /
           static_cast<double>(kFinePerMetre);
}

} // namespace

TEST_CASE("Поверхность тайла лежит на высоте, которую задал генератор") {
    const HillsGenerator generator(3);
    meshing::TileMesher mesher;
    for (int level = 0; level < terrain::kLevelCount; ++level) {
        const terrain::TileKey key{level, -2, 5};
        meshing::TileMesh tile;
        mesher.build({generator, {}}, key, tile);
        const double step = static_cast<double>(terrain::voxel_size(level)) / kUnitsPerMetre;
        double worst = 0;
        for (std::size_t i = 0; i < tile.mesh.positions.size(); ++i) {
            const Vec3f local = tile.mesh.positions[i];
            const double x = static_cast<double>(tile.origin_x) / kUnitsPerMetre + local.x;
            const double y = static_cast<double>(tile.origin_y) / kUnitsPerMetre + local.y;
            const double z = static_cast<double>(tile.origin_z) / kUnitsPerMetre + local.z;
            const double error = y - surface_height(generator, x, z);
            worst = std::max(worst, std::abs(error));
            CHECK(error < 0.05 * step); // Юбка только ниже земли, никогда не выше.
            CHECK(tile.mesh.normals[i].y > 0.9F);
        }
        MESSAGE("уровень ", level, ": вершин ", tile.mesh.positions.size(), ", треугольников ",
                tile.mesh.indices.size() / 3, ", ошибка высоты до ", worst, " м");
        CHECK(worst < 0.13 * std::max(1.0, 2 * step)); // Столько свисает юбка.
    }
}

TEST_CASE("Соседние тайлы одного уровня сходятся вершина в вершину") {
    const HillsGenerator generator(3);
    meshing::TileMesher mesher;
    meshing::TileMesh left;
    meshing::TileMesh right;
    mesher.build({generator, {}}, {0, 0, 0}, left);
    mesher.build({generator, {}}, {0, 1, 0}, right);

    std::set<std::tuple<long, long, long>> points;
    const auto grid_point = [](const meshing::TileMesh& tile, Vec3f p) {
        return std::tuple{std::lround((static_cast<float>(tile.origin_x) / 256 + p.x) * 1000),
                          std::lround((static_cast<float>(tile.origin_y) / 256 + p.y) * 1000),
                          std::lround((static_cast<float>(tile.origin_z) / 256 + p.z) * 1000)};
    };
    for (const Vec3f p : left.mesh.positions) {
        points.insert(grid_point(left, p));
    }
    int shared = 0;
    for (const Vec3f p : right.mesh.positions) {
        shared += static_cast<int>(points.count(grid_point(right, p)));
    }
    CHECK(shared >= terrain::kTileCells / 4);
}

TEST_CASE("Яма видна на поверхности, а её дно не покрыто травой") {
    terrain::TerrainStore store{HillsGenerator(3)};
    const std::int64_t y = store.natural_height(16, 16) / (kFinePerMetre / 4);
    for (std::int64_t x = 12; x <= 20; ++x) {
        for (std::int64_t z = 12; z <= 20; ++z) {
            for (std::int64_t up = -8; up <= 2; ++up) {
                store.set_dense({x, y + up, z}, terrain::density_of(0));
            }
        }
    }
    store.refresh();
    meshing::TileMesher mesher;
    for (int level = 0; level < 3; ++level) {
        const terrain::TileKey key{level, 0, 0};
        meshing::TileMesh tile;
        mesher.build(store.snapshot(meshing::TileMesher::reach(key)), key, tile);
        float deepest = 0;
        for (const meshing::Paint& paint : tile.paint) {
            deepest = std::max(deepest, paint.depth);
        }
        CAPTURE(level);
        CHECK(deepest > 1.5F);
        CHECK(deepest < 2.6F);
    }
}
