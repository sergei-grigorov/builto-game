#pragma once

#include "builto/meshing/density_grid.hpp"
#include "builto/meshing/surface_nets.hpp"
#include "builto/terrain/terrain_store.hpp"
#include "builto/terrain/tile.hpp"

#include <vector>

namespace builto::meshing {

/// Чем покрыта поверхность в вершине. Цвет по этим числам выбирает показ.
struct Paint {
    float depth = 0; ///< Метров под нетронутой поверхностью: у травы ноль, в яме больше.
    float loose = 0; ///< Насколько покрыто рыхлой землёй, от 0 до 1.
    float made = 0; ///< Насколько покрыто утрамбованной насыпью, от 0 до 1.
};

/// Поверхность одного тайла и её место в мире.
struct TileMesh {
    Coord origin_x = 0;
    Coord origin_y = 0;
    Coord origin_z = 0;
    Mesh mesh;                ///< Вершины в метрах от начала.
    std::vector<Paint> paint; ///< По одному на вершину.
};

/// Строит поверхность тайла по снимку земли. Держит рабочую память, поэтому на каждый поток нужен
/// свой.
class TileMesher {
public:
    void build(const terrain::TerrainSnapshot& snapshot, const terrain::TileKey& key,
               TileMesh& result);

    /// Участок сетки, от которого зависит тайл: для него и нужен снимок.
    [[nodiscard]] static terrain::NodeBox reach(const terrain::TileKey& key) noexcept;

private:
    void apply_changes(const terrain::TerrainSnapshot& snapshot, const terrain::TileKey& key,
                       std::int64_t bottom);
    /// Есть ли изменённая земля на этой вертикали сетки тайла.
    [[nodiscard]] bool edited_column(int x, int z) const;
    void paint_vertices(TileMesh& result, float step) const;

    std::vector<FineHeight> heights_;
    DensityGrid grid_;
    // Покрытие в тех же узлах. Пусты, если тайл не тронут.
    DensityGrid loose_;
    DensityGrid made_;
    std::vector<std::uint8_t> edited_columns_;
    SurfaceNets surface_;
};

} // namespace builto::meshing
