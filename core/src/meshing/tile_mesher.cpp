#include "builto/meshing/tile_mesher.hpp"

#include <algorithm>
#include <limits>

namespace builto::meshing {

void TileMesher::build(const worldgen::HillsGenerator& generator, const terrain::TileKey& key,
                       TileMesh& result) {
    constexpr int kNodes = terrain::kTileCells + 2;
    constexpr int kFinePerCoordBits = kFineBits - kCoordBits;
    constexpr int kFinePerDensity = kFinePerMetre / DensityGrid::kValuesPerMetre;

    const Coord step = terrain::voxel_size(key.level);
    const Coord size = terrain::tile_size(key.level);
    result.origin_x = key.x * size;
    result.origin_z = key.z * size;

    heights_.resize(static_cast<std::size_t>(kNodes * kNodes));
    FineHeight lowest = std::numeric_limits<FineHeight>::max();
    FineHeight highest = std::numeric_limits<FineHeight>::min();
    auto next = heights_.begin();
    for (int x = 0; x < kNodes; ++x) {
        for (int z = 0; z < kNodes; ++z, ++next) {
            *next = generator.height(result.origin_x + (x - 1) * step,
                                     result.origin_z + (z - 1) * step);
            lowest = std::min(lowest, *next);
            highest = std::max(highest, *next);
        }
    }

    // Считаем только слой, где проходит поверхность, с узлом запаса снизу и сверху.
    const std::int64_t fine_step = step << kFinePerCoordBits;
    const std::int64_t bottom = floor_div(lowest, fine_step) - 1;
    const std::int64_t top = floor_div(highest, fine_step) + 2;
    result.origin_y = bottom * step;

    const int levels = static_cast<int>(top - bottom + 1);
    grid_.reset(kNodes, levels, kNodes);
    auto height = heights_.cbegin();
    for (int x = 0; x < kNodes; ++x) {
        for (int z = 0; z < kNodes; ++z, ++height) {
            DensityGrid::Value* column = grid_.column(x, z);
            for (int y = 0; y < levels; ++y) {
                const std::int64_t depth = *height - (bottom + y) * fine_step;
                column[y] = static_cast<DensityGrid::Value>(
                    std::clamp<std::int64_t>(floor_div(depth, kFinePerDensity),
                                             std::numeric_limits<DensityGrid::Value>::min(),
                                             std::numeric_limits<DensityGrid::Value>::max()));
            }
        }
    }
    surface_.build(grid_, static_cast<float>(step) / static_cast<float>(kUnitsPerMetre),
                   result.mesh);
}

} // namespace builto::meshing
