#pragma once

#include "builto/meshing/rim_builder.hpp"
#include "builto/terrain/terrain_store.hpp"
#include "builto/terrain/tile.hpp"

#include <cstdint>
#include <vector>

namespace builto::meshing {

/// Показывает кучи рыхлой земли: из ровной горки, которую насыпал мир, лепит наползающие друг на
/// друга округлые пласты с волнистым низом и кладёт сверху комья. Сам мир при этом не меняется.
///
/// UV.x ленты - оттенок пласта, от 0 до 1, у комьев больше единицы. UV.y - высота над подошвой.
class MoundBuilder {
public:
    /// Узлов вокруг тайла, от которых зависит форма.
    static constexpr int kMargin = 9;

    /// Прочитать рыхлую землю тайла. Вернёт false, если её нет.
    bool read(const terrain::TerrainSnapshot& snapshot, const terrain::TileKey& key);
    void build(float origin_y, Ribbon& result);

    /// Толщина рыхлого слоя и высота земли под ним, в метрах. Координаты - от края тайла.
    struct Layer {
        float thickness = 0;
        float base = 0;
        bool known = false; ///< Рядом есть рыхлая земля, и base верна.
    };
    [[nodiscard]] Layer layer_at(float x, float z) const;
    /// Тень у подошвы кучи, от 0 до 1.
    [[nodiscard]] float shadow_at(float x, float z) const;

private:
    static constexpr int kSide = terrain::kTileCells + 1 + 2 * kMargin;

    /// Округлый пласт: вытянут вниз по склону.
    struct Lobe {
        Vec2f centre;
        Vec2f down;
        float along = 1; ///< Полудлина вдоль склона.
        float across = 1;
        float bulge = 0;
        float tint = 0;
    };
    struct Point {
        float height = -1; ///< Высота формы над землёй. Меньше нуля - кучи здесь нет.
        float tint = 0;
    };

    [[nodiscard]] static std::size_t index(int x, int z) noexcept {
        return static_cast<std::size_t>(x + kMargin) * static_cast<std::size_t>(kSide) +
               static_cast<std::size_t>(z + kMargin);
    }
    void spread(const terrain::TerrainSnapshot& snapshot, const terrain::TileKey& key);
    void place_lobes();
    [[nodiscard]] Point shape_at(float x, float z) const;
    void add_clods(float origin_y, Ribbon& result) const;
    static void add_ball(Vec3f centre, float radius, std::uint32_t seed, Ribbon& result);

    float origin_x_ = 0;
    float origin_z_ = 0;
    std::vector<float> thick_;
    std::vector<float> base_;
    std::vector<std::uint8_t> known_;
    std::vector<Lobe> lobes_;
    /// Какие пласты накрывают каждую клетку участка: перебирать все ради одной точки дорого.
    std::vector<std::vector<std::uint16_t>> cover_;
};

} // namespace builto::meshing
