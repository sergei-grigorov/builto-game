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
/// Тогда соседние тайлы одного уровня сходятся вершина в вершину. По краям добавляется узкая
/// юбка: она закрывает щель там, где сходятся тайлы разной подробности.
class SurfaceNets {
public:
    /// Вершины получаются в метрах от узла (1, 0, 1) сетки.
    void build(const DensityGrid& grid, float step, Mesh& mesh);

private:
    struct Cell {
        int x;
        int z;
    };

    void place_vertices(const DensityGrid& grid, Mesh& mesh);
    void connect(const DensityGrid& grid, Mesh& mesh);
    void add_quad(const std::uint32_t (&corners)[4], bool flip, Mesh& mesh);
    void add_skirt(std::uint32_t from, std::uint32_t to, Mesh& mesh);
    [[nodiscard]] std::uint32_t skirt_vertex(std::uint32_t source, Vec3f outward, Mesh& mesh);

    std::vector<std::uint32_t> vertex_of_cell_;
    std::vector<Cell> cell_of_vertex_;
    int cells_x_ = 0;
    int cells_y_ = 0;
    int cells_z_ = 0;
    float step_ = 1.0F;
};

} // namespace builto::meshing
