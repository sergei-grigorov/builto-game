#include "builto/meshing/surface_nets.hpp"

#include <array>
#include <cstddef>
#include <utility>

namespace builto::meshing {
namespace {

constexpr std::uint32_t kNoVertex = 0xFFFFFFFFU;

// Углы ячейки: бит 0 - x, бит 1 - y, бит 2 - z.
constexpr std::array<std::array<int, 2>, 12> kCellEdges{{
    {0, 1},
    {2, 3},
    {4, 5},
    {6, 7},
    {0, 2},
    {1, 3},
    {4, 6},
    {5, 7},
    {0, 4},
    {1, 5},
    {2, 6},
    {3, 7},
}};

constexpr Vec3f corner_offset(int corner) noexcept {
    return {static_cast<float>(corner & 1), static_cast<float>((corner >> 1) & 1),
            static_cast<float>((corner >> 2) & 1)};
}

} // namespace

void SurfaceNets::build(const DensityGrid& grid, float step, Mesh& mesh) {
    mesh.clear();
    cells_x_ = grid.size_x() - 1;
    cells_y_ = grid.size_y() - 1;
    cells_z_ = grid.size_z() - 1;
    step_ = step;
    vertex_of_cell_.assign(static_cast<std::size_t>(cells_x_) * static_cast<std::size_t>(cells_y_) *
                               static_cast<std::size_t>(cells_z_),
                           kNoVertex);
    cell_of_vertex_.clear();
    rims_.clear();
    place_vertices(grid, mesh);
    connect(grid, mesh);
}

void SurfaceNets::place_vertices(const DensityGrid& grid, Mesh& mesh) {
    std::size_t cell = 0;
    for (int x = 0; x < cells_x_; ++x) {
        for (int z = 0; z < cells_z_; ++z) {
            for (int y = 0; y < cells_y_; ++y, ++cell) {
                std::array<float, 8> value{};
                unsigned solid = 0;
                for (int corner = 0; corner < 8; ++corner) {
                    const DensityGrid::Value density =
                        grid.at(x + (corner & 1), y + ((corner >> 1) & 1), z + (corner >> 2));
                    value[static_cast<std::size_t>(corner)] = static_cast<float>(density);
                    solid |= (density > 0 ? 1U : 0U) << corner;
                }
                if (solid == 0U || solid == 0xFFU) {
                    continue;
                }

                Vec3f sum{};
                int crossings = 0;
                for (const auto& [a, b] : kCellEdges) {
                    if (((solid >> a) & 1U) == ((solid >> b) & 1U)) {
                        continue;
                    }
                    const float va = value[static_cast<std::size_t>(a)];
                    const float vb = value[static_cast<std::size_t>(b)];
                    const float t = va / (va - vb);
                    sum = sum + corner_offset(a) * (1.0F - t) + corner_offset(b) * t;
                    ++crossings;
                }
                const Vec3f local = sum * (1.0F / static_cast<float>(crossings));

                // Нормаль смотрит туда, где плотность убывает быстрее всего.
                const auto slope = [&value](int axis, float u, float v) {
                    const int a = 1 << axis;
                    const int b = 1 << ((axis + 1) % 3);
                    const int c = 1 << ((axis + 2) % 3);
                    const auto drop = [&](int corner) {
                        return value[static_cast<std::size_t>(corner)] -
                               value[static_cast<std::size_t>(corner | a)];
                    };
                    return (drop(0) * (1 - u) + drop(b) * u) * (1 - v) +
                           (drop(c) * (1 - u) + drop(b | c) * u) * v;
                };
                const Vec3f normal{slope(0, local.y, local.z), slope(1, local.z, local.x),
                                   slope(2, local.x, local.y)};

                vertex_of_cell_[cell] = static_cast<std::uint32_t>(mesh.positions.size());
                cell_of_vertex_.push_back({x, z});
                mesh.positions.push_back({(static_cast<float>(x - 1) + local.x) * step_,
                                          (static_cast<float>(y) + local.y) * step_,
                                          (static_cast<float>(z - 1) + local.z) * step_});
                mesh.normals.push_back(normalized(normal));
            }
        }
    }
}

void SurfaceNets::connect(const DensityGrid& grid, Mesh& mesh) {
    const auto vertex = [this](int x, int y, int z) {
        return vertex_of_cell_[(static_cast<std::size_t>(x) * static_cast<std::size_t>(cells_z_) +
                                static_cast<std::size_t>(z)) *
                                   static_cast<std::size_t>(cells_y_) +
                               static_cast<std::size_t>(y)];
    };
    // Каждое ребро сетки, где земля граничит с воздухом, даёт четырёхугольник из четырёх ячеек
    // вокруг него. Рёбра на дальнем краю принадлежат соседнему тайлу.
    for (int x = 1; x < cells_x_; ++x) {
        for (int z = 1; z < cells_z_; ++z) {
            for (int y = 0; y < cells_y_; ++y) {
                const bool solid = grid.at(x, y, z) > 0;
                if (solid != (grid.at(x, y + 1, z) > 0)) {
                    add_quad({vertex(x - 1, y, z - 1), vertex(x, y, z - 1), vertex(x, y, z),
                              vertex(x - 1, y, z)},
                             !solid, mesh);
                }
                if (y == 0) {
                    continue;
                }
                if (solid != (grid.at(x + 1, y, z) > 0)) {
                    add_quad({vertex(x, y - 1, z - 1), vertex(x, y - 1, z), vertex(x, y, z),
                              vertex(x, y, z - 1)},
                             !solid, mesh);
                }
                if (solid != (grid.at(x, y, z + 1) > 0)) {
                    add_quad({vertex(x - 1, y - 1, z), vertex(x, y - 1, z), vertex(x, y, z),
                              vertex(x - 1, y, z)},
                             solid, mesh);
                }
            }
        }
    }
}

void SurfaceNets::add_quad(const std::uint32_t (&corners)[4], bool flip, Mesh& mesh) {
    std::array<std::uint32_t, 4> quad{corners[0], corners[1], corners[2], corners[3]};
    if (flip) {
        std::swap(quad[1], quad[3]);
    }
    // Режем по короткой диагонали: на гребнях меньше заломов.
    const auto distance = [&mesh, &quad](std::size_t a, std::size_t b) {
        const Vec3f d = mesh.positions[quad[a]] - mesh.positions[quad[b]];
        return dot(d, d);
    };
    if (distance(0, 2) <= distance(1, 3)) {
        mesh.indices.insert(mesh.indices.end(),
                            {quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]});
    } else {
        mesh.indices.insert(mesh.indices.end(),
                            {quad[1], quad[2], quad[3], quad[1], quad[3], quad[0]});
    }
    for (std::size_t i = 0; i < 4; ++i) {
        note_rim(quad[i], quad[(i + 1) % 4]);
    }
}

void SurfaceNets::note_rim(std::uint32_t from, std::uint32_t to) {
    const Cell a = cell_of_vertex_[from];
    const Cell b = cell_of_vertex_[to];
    if (a.x == b.x && (a.x == 0 || a.x == cells_x_ - 1)) {
        rims_.push_back({from, to, {a.x == 0 ? -1.0F : 1.0F, 0, 0}});
    } else if (a.z == b.z && (a.z == 0 || a.z == cells_z_ - 1)) {
        rims_.push_back({from, to, {0, 0, a.z == 0 ? -1.0F : 1.0F}});
    }
}

void SurfaceNets::add_skirt(const Rim& rim, Mesh& mesh) const {
    const auto extend = [&](std::uint32_t source) {
        const Vec3f normal = mesh.normals[source];
        // Продолжаем землю наружу вдоль склона и чуть утапливаем, чтобы юбка не спорила с соседом.
        const Vec3f along = rim.outward - normal * dot(rim.outward, normal);
        const Vec3f position =
            mesh.positions[source] + along * (step_ * 1.25F) - normal * (step_ * 0.2F);
        mesh.positions.push_back(position);
        mesh.normals.push_back(normal);
        return static_cast<std::uint32_t>(mesh.positions.size() - 1);
    };
    const std::uint32_t outer_from = extend(rim.from);
    const std::uint32_t outer_to = extend(rim.to);
    mesh.indices.insert(mesh.indices.end(),
                        {rim.to, rim.from, outer_from, rim.to, outer_from, outer_to});
}

} // namespace builto::meshing
