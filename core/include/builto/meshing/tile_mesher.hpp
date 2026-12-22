#pragma once

#include "builto/meshing/density_grid.hpp"
#include "builto/meshing/surface_nets.hpp"
#include "builto/terrain/tile.hpp"
#include "builto/worldgen/hills_generator.hpp"

#include <vector>

namespace builto::meshing {

/// Поверхность одного тайла и её место в мире.
struct TileMesh {
    Coord origin_x = 0;
    Coord origin_y = 0;
    Coord origin_z = 0;
    Mesh mesh; ///< Вершины в метрах от начала.
};

/// Строит поверхность тайла. Держит рабочую память, поэтому на каждый поток нужен свой.
class TileMesher {
public:
    void build(const worldgen::HillsGenerator& generator, const terrain::TileKey& key,
               TileMesh& result);

private:
    std::vector<FineHeight> heights_;
    DensityGrid grid_;
    SurfaceNets surface_;
};

} // namespace builto::meshing
