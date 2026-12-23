#pragma once

#include "builto/meshing/density_grid.hpp"
#include "builto/meshing/mound_builder.hpp"
#include "builto/meshing/rim_builder.hpp"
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
    float sky = 1; ///< Сколько неба видно: 1 под открытым небом, 0 в глубине хода.
};

/// Поверхность одного тайла и её место в мире.
struct TileMesh {
    Coord origin_x = 0;
    Coord origin_y = 0;
    Coord origin_z = 0;
    Mesh mesh;                ///< Вершины в метрах от начала.
    std::vector<Paint> paint; ///< По одному на вершину.
    Ribbon turf;              ///< Дёрн, который свисает с краёв ям.
    Ribbon mounds;            ///< Кучи рыхлой земли.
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
    /// Пересчитать сетку на шаг в detail раз мельче, сгладив её.
    void refine(int detail);
    /// Нетронутый тайл: ровная сетка по высотам, крупнее вокселя.
    void build_flat(const worldgen::HillsGenerator& generator, const terrain::TileKey& key,
                    TileMesh& result) const;
    void build_rims(TileMesh& result, float step);
    /// Сглаженная плотность в метрах. Координаты - в узлах сетки тайла.
    [[nodiscard]] float spline(float x, float y, float z) const;
    /// Убрать с поверхности горки, которые показывает MoundBuilder, и положить тень у подошвы.
    void flatten_mounds(TileMesh& result) const;
    [[nodiscard]] float open_sky(int x, int y, int z) const;
    void paint_vertices(TileMesh& result, float step) const;

    std::vector<FineHeight> heights_;
    DensityGrid grid_;
    DensityGrid fine_;
    // Покрытие в тех же узлах. Пусты, если тайл не тронут.
    DensityGrid loose_;
    DensityGrid made_;
    std::vector<std::uint8_t> edited_columns_;
    std::vector<float> rows_;
    std::vector<float> sheets_;
    SurfaceNets surface_;
    RimBuilder rims_;
    MoundBuilder mounds_;
    RimMap map_;
};

} // namespace builto::meshing
