#pragma once

#include "builto/foundation/vec3.hpp"
#include "builto/meshing/density_grid.hpp"

#include <cstdint>
#include <vector>

namespace builto::meshing {

/// Готовая поверхность. Треугольники обходятся по часовой стрелке, если смотреть снаружи.
struct Mesh {
    std::vector<Vec3f> positions;
    std::vector<Vec3f> normals;
    std::vector<std::uint32_t> indices;

    void clear() noexcept {
        positions.clear();
        normals.clear();
        indices.clear();
    }
};

/// Строит гладкую поверхность методом surface nets: одна вершина на ячейку, через которую
/// проходит граница земли.
///
/// Сетка берётся с запасом в один узел с каждой стороны по x и z: узел 1 лежит на краю тайла.
/// Тогда соседние тайлы одного уровня сходятся вершина в вершину.
class SurfaceNets {
public:
    /// Вершины получаются в метрах от узла (1, 0, 1) сетки.
    void build(const DensityGrid& grid, float step, Mesh& mesh);

    /// Добавить по краям последней построенной поверхности узкую юбку: она закрывает щель там,
    /// где сходятся тайлы разной подробности. wanted(вершина) решает, нужна ли юбка в этом месте.
    /// Возвращает для каждой новой вершины ту, из которой она выросла.
    template <typename Wanted>
    std::vector<std::uint32_t> add_skirts(Mesh& mesh, Wanted&& wanted) {
        std::vector<std::uint32_t> sources;
        for (const Rim& rim : rims_) {
            if (wanted(rim.from) && wanted(rim.to)) {
                add_skirt(rim, mesh);
                sources.push_back(rim.from);
                sources.push_back(rim.to);
            }
        }
        return sources;
    }

private:
    /// Ребро поверхности на краю тайла и направление от тайла наружу.
    struct Rim {
        std::uint32_t from;
        std::uint32_t to;
        Vec3f outward;
    };

    struct Cell {
        int x;
        int z;
    };

    void place_vertices(const DensityGrid& grid, Mesh& mesh);
    void connect(const DensityGrid& grid, Mesh& mesh);
    void add_quad(const std::uint32_t (&corners)[4], bool flip, Mesh& mesh);
    void note_rim(std::uint32_t from, std::uint32_t to);
    void add_skirt(const Rim& rim, Mesh& mesh) const;

    std::vector<std::uint32_t> vertex_of_cell_;
    std::vector<Cell> cell_of_vertex_;
    std::vector<Rim> rims_;
    int cells_x_ = 0;
    int cells_y_ = 0;
    int cells_z_ = 0;
    float step_ = 1.0F;
};

} // namespace builto::meshing
