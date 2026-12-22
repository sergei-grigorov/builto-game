#include "builto/meshing/tile_mesher.hpp"

#include <algorithm>
#include <cmath>
#include <limits>

namespace builto::meshing {
namespace {

using terrain::Chunk;
using terrain::Node;

constexpr int kNodes = terrain::kTileCells + 2;
static_assert(DensityGrid::kValuesPerMetre == terrain::kDensityPerMetre);

/// Узел мировой сетки для первого узла тайла: на шаг раньше его края.
Node first_node(const terrain::TileKey& key) noexcept {
    return {(key.x * terrain::kTileCells - 1) * (std::int64_t{1} << key.level), 0,
            (key.z * terrain::kTileCells - 1) * (std::int64_t{1} << key.level)};
}

} // namespace

terrain::NodeBox TileMesher::reach(const terrain::TileKey& key) noexcept {
    const Node first = first_node(key);
    const std::int64_t span = std::int64_t{kNodes - 1} << key.level;
    constexpr std::int64_t kSky = 1024;
    return {{first.x, 0, first.z}, {first.x + span, kSky, first.z + span}};
}

void TileMesher::build(const terrain::TerrainSnapshot& snapshot, const terrain::TileKey& key,
                       TileMesh& result) {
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
            *next = snapshot.generator().height(result.origin_x + (x - 1) * step,
                                                result.origin_z + (z - 1) * step);
            lowest = std::min(lowest, *next);
            highest = std::max(highest, *next);
        }
    }

    // Считаем только слой, где проходит поверхность, с узлом запаса снизу и сверху.
    const std::int64_t fine_step = step << (kFineBits - kCoordBits);
    std::int64_t bottom = floor_div(lowest, fine_step) - 1;
    std::int64_t top = floor_div(highest, fine_step) + 2;
    for (const terrain::TerrainSnapshot::Piece& piece : snapshot.pieces()) {
        const std::int64_t low = piece.key.y << Chunk::kBits;
        bottom = std::min(bottom, (low >> key.level) - 1);
        top = std::max(top, ((low + Chunk::kSize) >> key.level) + 1);
    }
    result.origin_y = bottom * step;

    const int levels = static_cast<int>(top - bottom + 1);
    grid_.reset(kNodes, levels, kNodes);
    auto height = heights_.cbegin();
    for (int x = 0; x < kNodes; ++x) {
        for (int z = 0; z < kNodes; ++z, ++height) {
            DensityGrid::Value* column = grid_.column(x, z);
            for (int y = 0; y < levels; ++y) {
                column[y] = terrain::natural_density(*height, (bottom + y) << key.level);
            }
        }
    }
    loose_.reset(0, 0, 0);
    if (!snapshot.pieces().empty()) {
        loose_.reset(kNodes, levels, kNodes);
        for (int x = 0; x < kNodes; ++x) {
            for (int z = 0; z < kNodes; ++z) {
                std::fill_n(loose_.column(x, z), levels, DensityGrid::Value{0});
            }
        }
        apply_changes(snapshot, key, bottom);
    }

    const float metres_per_step = static_cast<float>(step) / static_cast<float>(kUnitsPerMetre);
    surface_.build(grid_, metres_per_step, result.mesh);
    paint_vertices(result, metres_per_step);

    // У вырытого и насыпанного юбки нет: на стенке ямы она торчала бы из-за края. Соседний тайл
    // того же уровня и так сходится точно, а граница уровней проходит вдали от игрока.
    const auto untouched = [&result](std::uint32_t vertex) {
        const Paint& paint = result.paint[vertex];
        return std::abs(paint.depth) < 0.1F && paint.loose <= 0;
    };
    for (const std::uint32_t source : surface_.add_skirts(result.mesh, untouched)) {
        result.paint.push_back(Paint(result.paint[source]));
    }
}

void TileMesher::apply_changes(const terrain::TerrainSnapshot& snapshot,
                               const terrain::TileKey& key, std::int64_t bottom) {
    const Node first = first_node(key);
    for (const terrain::TerrainSnapshot::Piece& piece : snapshot.pieces()) {
        const std::int64_t base_y = piece.key.y << Chunk::kBits;
        for (int x = 0; x < kNodes; ++x) {
            const std::int64_t node_x = first.x + (std::int64_t{x} << key.level);
            if (node_x >> Chunk::kBits != piece.key.x) {
                continue;
            }
            for (int z = 0; z < kNodes; ++z) {
                const std::int64_t node_z = first.z + (std::int64_t{z} << key.level);
                if (node_z >> Chunk::kBits != piece.key.z) {
                    continue;
                }
                // Первый узел тайла внутри куска: на грубых уровнях берём каждый 2-й, 4-й, 8-й.
                const std::int64_t stride = std::int64_t{1} << key.level;
                for (std::int64_t y = (base_y + stride - 1) >> key.level;
                     (y << key.level) < base_y + Chunk::kSize; ++y) {
                    const std::size_t index = Chunk::index({node_x, y << key.level, node_z});
                    const int row = static_cast<int>(y - bottom);
                    grid_.at(x, row, z) = piece.chunk->field[index];
                    loose_.at(x, row, z) =
                        static_cast<DensityGrid::Value>(piece.chunk->loose[index]);
                }
            }
        }
    }
}

void TileMesher::paint_vertices(TileMesh& result, float step) const {
    result.paint.resize(result.mesh.positions.size());
    const auto height_at = [this](int x, int z) {
        return static_cast<float>(heights_[static_cast<std::size_t>(x * kNodes + z)]) /
               static_cast<float>(kFinePerMetre);
    };
    const float base = static_cast<float>(result.origin_y) / static_cast<float>(kUnitsPerMetre);
    for (std::size_t i = 0; i < result.paint.size(); ++i) {
        const Vec3f place = result.mesh.positions[i];
        const float grid_x = std::clamp(place.x / step + 1, 0.0F, float{kNodes - 1.001F});
        const float grid_z = std::clamp(place.z / step + 1, 0.0F, float{kNodes - 1.001F});
        const int x = static_cast<int>(grid_x);
        const int z = static_cast<int>(grid_z);
        const float u = grid_x - static_cast<float>(x);
        const float v = grid_z - static_cast<float>(z);
        const float height = (height_at(x, z) * (1 - u) + height_at(x + 1, z) * u) * (1 - v) +
                             (height_at(x, z + 1) * (1 - u) + height_at(x + 1, z + 1) * u) * v;
        Paint paint{height - (base + place.y), 0};
        if (loose_.size_x() != 0) {
            const int y = std::clamp(static_cast<int>(place.y / step), 0, grid_.size_y() - 2);
            float sum = 0;
            for (int corner = 0; corner < 8; ++corner) {
                sum += static_cast<float>(
                    loose_.at(x + (corner & 1), y + ((corner >> 1) & 1), z + (corner >> 2)));
            }
            // Обычно земля занимает нижнюю половину ячейки: четыре полных угла из восьми.
            paint.loose = std::min(sum / static_cast<float>(4 * terrain::kFullCell), 1.0F);
        }
        result.paint[i] = paint;
    }
}

} // namespace builto::meshing
