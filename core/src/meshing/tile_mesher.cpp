#include "builto/meshing/tile_mesher.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <limits>

namespace builto::meshing {
namespace {

using terrain::Chunk;
using terrain::Node;

/// Узлов запаса с каждой стороны: по ним сглаживается поверхность у края тайла.
constexpr int kLead = 2;
constexpr int kNodes = terrain::kTileCells + 1 + 2 * kLead;
static_assert(DensityGrid::kValuesPerMetre == terrain::kDensityPerMetre);

/// Узел мировой сетки для первого узла тайла: на kLead шагов раньше его края.
Node first_node(const terrain::TileKey& key) noexcept {
    return {(key.x * terrain::kTileCells - kLead) * (std::int64_t{1} << key.level), 0,
            (key.z * terrain::kTileCells - kLead) * (std::int64_t{1} << key.level)};
}

} // namespace

terrain::NodeBox TileMesher::reach(const terrain::TileKey& key) noexcept {
    // Кучи вблизи лепятся с оглядкой на соседей, поэтому подробному тайлу нужно больше земли
    // вокруг.
    const Node first = first_node(key);
    const std::int64_t span = std::int64_t{kNodes - 1} << key.level;
    const std::int64_t more = key.level == 0 ? MoundBuilder::kMargin - kLead : 0;
    constexpr std::int64_t kSky = 1024;
    return {{first.x - more, 0, first.z - more},
            {first.x + span + more, kSky, first.z + span + more}};
}

void TileMesher::build(const terrain::TerrainSnapshot& snapshot, const terrain::TileKey& key,
                       TileMesh& result) {
    const Coord step = terrain::voxel_size(key.level);
    const Coord size = terrain::tile_size(key.level);
    result.origin_x = key.x * size;
    result.origin_z = key.z * size;
    result.turf.clear();
    result.mounds.clear();
    if (snapshot.pieces().empty()) {
        build_flat(snapshot.generator(), key, result);
        return;
    }

    heights_.resize(static_cast<std::size_t>(kNodes * kNodes));
    FineHeight lowest = std::numeric_limits<FineHeight>::max();
    FineHeight highest = std::numeric_limits<FineHeight>::min();
    auto next = heights_.begin();
    for (int x = 0; x < kNodes; ++x) {
        for (int z = 0; z < kNodes; ++z, ++next) {
            *next = snapshot.generator().height(result.origin_x + (x - kLead) * step,
                                                result.origin_z + (z - kLead) * step);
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
    const bool edited = !snapshot.pieces().empty();
    for (DensityGrid* cover : {&loose_, &made_}) {
        cover->reset(0, 0, 0);
        if (edited) {
            cover->reset(kNodes, levels, kNodes);
            for (int x = 0; x < kNodes; ++x) {
                for (int z = 0; z < kNodes; ++z) {
                    std::fill_n(cover->column(x, z), levels, DensityGrid::Value{0});
                }
            }
        }
    }
    if (edited) {
        edited_columns_.assign(static_cast<std::size_t>(kNodes * kNodes), 0);
        apply_changes(snapshot, key, bottom);
    }

    const float metres_per_step = static_cast<float>(step) / static_cast<float>(kUnitsPerMetre);
    const int detail = edited && key.level == 0 ? 2 : 1;
    refine(detail);
    surface_.build(fine_, metres_per_step / static_cast<float>(detail), result.mesh);
    paint_vertices(result, metres_per_step);
    if (key.level == 0) {
        const bool heaps = mounds_.read(snapshot, key);
        if (heaps) {
            flatten_mounds(result);
        }
        build_rims(result, metres_per_step);
        if (heaps) {
            mounds_.build(static_cast<float>(static_cast<double>(result.origin_y) / kUnitsPerMetre),
                          result.mounds);
        }
    }

    // Рядом с раскопом юбки нет: из-за края ямы она торчала бы клином. Соседний тайл того же уровня
    // и так сходится точно, а граница уровней проходит вдали от игрока.
    const auto untouched = [&](std::uint32_t vertex) {
        const Vec3f place = result.mesh.positions[vertex];
        return !edited ||
               !edited_column(static_cast<int>(place.x / metres_per_step + kLead + 0.5F),
                              static_cast<int>(place.z / metres_per_step + kLead + 0.5F));
    };
    for (const std::uint32_t source : surface_.add_skirts(result.mesh, untouched)) {
        result.paint.push_back(Paint(result.paint[source]));
    }
}

void TileMesher::build_flat(const worldgen::HillsGenerator& generator, const terrain::TileKey& key,
                            TileMesh& result) const {
    // Холмы пологие: на метровой клетке ошибка высоты - миллиметры, а треугольников в десятки раз
    // меньше, чем у вокселей.
    const int cells = key.level == 0 ? terrain::kTileCells / 4 : terrain::kTileCells / 2;
    const Coord step = terrain::tile_size(key.level) / cells;
    const auto height = [&](Coord x, Coord z) {
        return generator.height(result.origin_x + x, result.origin_z + z);
    };
    const auto metres_of = [](std::int64_t fine) {
        return static_cast<float>(static_cast<double>(fine) / kFinePerMetre);
    };
    result.origin_y =
        generator.height(result.origin_x, result.origin_z) >> (kFineBits - kCoordBits);
    const std::int64_t base = result.origin_y << (kFineBits - kCoordBits);
    Mesh& mesh = result.mesh;
    mesh.clear();
    const auto add = [&](int x, int z, float drop) {
        const Coord px = x * step;
        const Coord pz = z * step;
        constexpr Coord kReach = kUnitsPerMetre / 2;
        const float dx = metres_of(height(px - kReach, pz) - height(px + kReach, pz));
        const float dz = metres_of(height(px, pz - kReach) - height(px, pz + kReach));
        mesh.positions.push_back({static_cast<float>(px) / kUnitsPerMetre,
                                  metres_of(height(px, pz) - base) - drop,
                                  static_cast<float>(pz) / kUnitsPerMetre});
        mesh.normals.push_back(normalized(Vec3f{dx, 1, dz}));
        return static_cast<std::uint32_t>(mesh.positions.size() - 1);
    };
    for (int x = 0; x <= cells; ++x) {
        for (int z = 0; z <= cells; ++z) {
            (void)add(x, z, 0);
        }
    }
    const auto at = [cells](int x, int z) {
        return static_cast<std::uint32_t>(x * (cells + 1) + z);
    };
    const auto quad = [&mesh](std::uint32_t a, std::uint32_t b, std::uint32_t c, std::uint32_t d) {
        for (const std::uint32_t vertex : {a, b, c, a, c, d}) {
            mesh.indices.push_back(vertex);
        }
    };
    for (int x = 0; x < cells; ++x) {
        for (int z = 0; z < cells; ++z) {
            quad(at(x, z), at(x + 1, z), at(x + 1, z + 1), at(x, z + 1));
        }
    }
    // Юбка закрывает щели на стыке с тайлами другой подробности.
    const float drop = 0.12F * static_cast<float>(step) / kUnitsPerMetre;
    for (int i = 0; i < cells; ++i) {
        const int k = i + 1;
        quad(at(i, 0), add(i, 0, drop), add(k, 0, drop), at(k, 0));
        quad(at(k, cells), add(k, cells, drop), add(i, cells, drop), at(i, cells));
        quad(at(0, k), add(0, k, drop), add(0, i, drop), at(0, i));
        quad(at(cells, i), add(cells, i, drop), add(cells, k, drop), at(cells, k));
    }
    result.paint.assign(mesh.positions.size(), Paint{});
}

namespace {

/// Веса кубического сплайна в точке между вторым и третьим из четырёх узлов.
std::array<float, 4> spline_weights(float t) noexcept {
    const float r = 1 - t;
    return {r * r * r / 6, (3 * t * t * t - 6 * t * t + 4) / 6, (3 * r * r * r - 6 * r * r + 4) / 6,
            t * t * t / 6};
}

} // namespace

float TileMesher::spline(float x, float y, float z) const {
    const auto split = [](float value, int& first) {
        const float whole = std::floor(value);
        first = static_cast<int>(whole) - 1;
        return spline_weights(value - whole);
    };
    int bx = 0;
    int by = 0;
    int bz = 0;
    const std::array<float, 4> wx = split(x, bx);
    const std::array<float, 4> wy = split(y, by);
    const std::array<float, 4> wz = split(z, bz);
    float sum = 0;
    for (int i = 0; i < 4; ++i) {
        for (int j = 0; j < 4; ++j) {
            const float weight = wx[static_cast<std::size_t>(i)] * wz[static_cast<std::size_t>(j)];
            if (weight <= 0) {
                continue;
            }
            const int nx = std::clamp(bx + i, 0, kNodes - 1);
            const int nz = std::clamp(bz + j, 0, kNodes - 1);
            for (int k = 0; k < 4; ++k) {
                sum +=
                    weight * wy[static_cast<std::size_t>(k)] *
                    static_cast<float>(grid_.at(nx, std::clamp(by + k, 0, grid_.size_y() - 1), nz));
            }
        }
    }
    return sum / terrain::kDensityPerMetre;
}

void TileMesher::build_rims(TileMesh& result, float step) {
    constexpr int kDetail = 2;
    constexpr float kTurfLevel = -0.16F; ///< Глубина, на которой ищем край дёрна.
    const int cells = terrain::kTileCells * kDetail;
    const float origin_y =
        static_cast<float>(static_cast<double>(result.origin_y) / kUnitsPerMetre);
    const Vec2f origin{static_cast<float>(result.origin_x) / kUnitsPerMetre,
                       static_cast<float>(result.origin_z) / kUnitsPerMetre};
    map_.reset(cells, step / kDetail);
    const auto fill = [&](float level) {
        bool inside = false;
        bool outside = false;
        for (int x = -RimMap::kMargin; x <= cells + RimMap::kMargin; ++x) {
            for (int z = -RimMap::kMargin; z <= cells + RimMap::kMargin; ++z) {
                const std::size_t index = map_.index(x, z);
                const float nx = static_cast<float>(x) / kDetail + kLead;
                const float nz = static_cast<float>(z) / kDetail + kLead;
                const int ix = std::min(static_cast<int>(nx), kNodes - 2);
                const int iz = std::min(static_cast<int>(nz), kNodes - 2);
                const float u = nx - static_cast<float>(ix);
                const float v = nz - static_cast<float>(iz);
                const auto height_at = [this](int hx, int hz) {
                    return static_cast<float>(
                               heights_[static_cast<std::size_t>(hx * kNodes + hz)]) /
                           static_cast<float>(kFinePerMetre);
                };
                const float height =
                    (height_at(ix, iz) * (1 - u) + height_at(ix + 1, iz) * u) * (1 - v) +
                    (height_at(ix, iz + 1) * (1 - u) + height_at(ix + 1, iz + 1) * u) * v -
                    origin_y;
                map_.height[index] = height;
                map_.value[index] = spline(nx, (height + level) / step, nz);
                map_.dent[index] = std::clamp(spline(nx, height / step, nz), -0.3F, 0.0F);
                const int row =
                    std::clamp(static_cast<int>(height / step + 0.5F), 0, grid_.size_y() - 1);
                const int cx = std::min(static_cast<int>(nx + 0.5F), kNodes - 1);
                const int cz = std::min(static_cast<int>(nz + 0.5F), kNodes - 1);
                map_.bare[index] =
                    static_cast<float>(std::max(loose_.at(cx, row, cz), made_.at(cx, row, cz))) /
                    255.0F;
                (map_.value[index] > 0 ? inside : outside) = true;
            }
        }
        return inside && outside;
    };
    if (fill(kTurfLevel)) {
        rims_.build_turf(map_, origin, result.turf);
    }
}

void TileMesher::refine(int detail) {
    // Кубический сплайн по узлам сетки: между ними поверхность идёт плавной дугой, а не хордой.
    // Соседний тайл считает те же точки из тех же узлов, поэтому стык точный.
    const int size = terrain::kTileCells * detail + 2;
    const int coarse_y = grid_.size_y();
    const int size_y = (coarse_y - 1) * detail + 1;
    fine_.reset(size, size_y, size);
    if (detail == 1) {
        for (int x = 0; x < size; ++x) {
            for (int z = 0; z < size; ++z) {
                std::copy_n(grid_.column(x + kLead - 1, z + kLead - 1), size_y, fine_.column(x, z));
            }
        }
        return;
    }
    struct Blend {
        std::array<int, 4> node;
        std::array<float, 4> weight;
    };
    const auto blend_at = [detail](int fine, int lead, int count) {
        const int whole = static_cast<int>(floor_div(fine, detail));
        const float t = static_cast<float>(fine - whole * detail) / static_cast<float>(detail);
        Blend blend{{}, spline_weights(t)};
        for (int i = 0; i < 4; ++i) {
            blend.node[static_cast<std::size_t>(i)] =
                std::clamp(whole - 1 + i + lead, 0, count - 1);
        }
        return blend;
    };
    // По одной оси за раз: сначала высота, потом z, потом x.
    const auto tall = static_cast<std::size_t>(size_y);
    rows_.resize(static_cast<std::size_t>(kNodes) * static_cast<std::size_t>(kNodes) * tall);
    std::vector<Blend> up;
    for (int y = 0; y < size_y; ++y) {
        up.push_back(blend_at(y, 0, coarse_y));
    }
    float* row = rows_.data();
    for (int x = 0; x < kNodes; ++x) {
        for (int z = 0; z < kNodes; ++z) {
            const DensityGrid::Value* column = grid_.column(x, z);
            for (const Blend& b : up) {
                *row++ = b.weight[0] * static_cast<float>(column[b.node[0]]) +
                         b.weight[1] * static_cast<float>(column[b.node[1]]) +
                         b.weight[2] * static_cast<float>(column[b.node[2]]) +
                         b.weight[3] * static_cast<float>(column[b.node[3]]);
            }
        }
    }
    const auto mix = [tall](const std::vector<float>& source,
                            const std::array<std::size_t, 4>& from, const Blend& b, auto&& store) {
        const float* a0 = source.data() + from[0];
        const float* a1 = source.data() + from[1];
        const float* a2 = source.data() + from[2];
        const float* a3 = source.data() + from[3];
        for (std::size_t y = 0; y < tall; ++y) {
            store(y, b.weight[0] * a0[y] + b.weight[1] * a1[y] + b.weight[2] * a2[y] +
                         b.weight[3] * a3[y]);
        }
    };
    sheets_.resize(static_cast<std::size_t>(kNodes) * static_cast<std::size_t>(size) * tall);
    for (int x = 0; x < kNodes; ++x) {
        for (int z = 0; z < size; ++z) {
            const Blend b = blend_at(z - 1, kLead, kNodes);
            std::array<std::size_t, 4> from{};
            for (std::size_t i = 0; i < 4; ++i) {
                from[i] = static_cast<std::size_t>(x * kNodes + b.node[i]) * tall;
            }
            float* target = sheets_.data() + static_cast<std::size_t>(x * size + z) * tall;
            mix(rows_, from, b, [target](std::size_t y, float value) { target[y] = value; });
        }
    }
    for (int x = 0; x < size; ++x) {
        const Blend b = blend_at(x - 1, kLead, kNodes);
        for (int z = 0; z < size; ++z) {
            std::array<std::size_t, 4> from{};
            for (std::size_t i = 0; i < 4; ++i) {
                from[i] = static_cast<std::size_t>(b.node[i] * size + z) * tall;
            }
            DensityGrid::Value* target = fine_.column(x, z);
            mix(sheets_, from, b, [target](std::size_t y, float value) {
                target[y] = static_cast<DensityGrid::Value>(std::lround(value));
            });
        }
    }
}

bool TileMesher::edited_column(int x, int z) const {
    const int column_x = std::clamp(x, 0, kNodes - 1);
    const int column_z = std::clamp(z, 0, kNodes - 1);
    return edited_columns_[static_cast<std::size_t>(column_x * kNodes + column_z)] != 0;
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
                edited_columns_[static_cast<std::size_t>(x * kNodes + z)] = 1;
                // Первый узел тайла внутри куска: на грубых уровнях берём каждый 2-й, 4-й, 8-й.
                const std::int64_t stride = std::int64_t{1} << key.level;
                for (std::int64_t y = (base_y + stride - 1) >> key.level;
                     (y << key.level) < base_y + Chunk::kSize; ++y) {
                    const std::size_t index = Chunk::index({node_x, y << key.level, node_z});
                    const int row = static_cast<int>(y - bottom);
                    grid_.at(x, row, z) = piece.chunk->field[index];
                    loose_.at(x, row, z) = piece.chunk->loose_cover[index];
                    made_.at(x, row, z) = piece.chunk->made_cover[index];
                }
            }
        }
    }
}

void TileMesher::flatten_mounds(TileMesh& result) const {
    const float origin_y =
        static_cast<float>(static_cast<double>(result.origin_y) / kUnitsPerMetre);
    for (std::size_t i = 0; i < result.mesh.positions.size(); ++i) {
        Vec3f& place = result.mesh.positions[i];
        Vec3f& normal = result.mesh.normals[i];
        const MoundBuilder::Layer layer = mounds_.layer_at(place.x, place.z);
        const float height = origin_y + place.y - layer.base;
        if (!layer.known || normal.y < 0.4F || height < -0.25F || height > layer.thickness + 0.3F) {
            continue;
        }
        Paint& paint = result.paint[i];
        const float target = layer.thickness > 0.02F ? -0.03F : 0.0F;
        if (height > target) {
            place.y -= height - target;
            paint.depth += height - target;
            normal = normalized(normal + Vec3f{0, 2, 0});
        }
        paint.loose = 0.18F * mounds_.shadow_at(place.x, place.z);
    }
}

float TileMesher::open_sky(int x, int y, int z) const {
    // Смотрим из узла вверх и по наклонным лучам: где упёрлись в землю, оттуда света нет.
    static constexpr int kRays[13][3] = {{0, 1, 0},  {1, 2, 0},  {-1, 2, 0}, {0, 2, 1},  {0, 2, -1},
                                         {1, 1, 0},  {-1, 1, 0}, {0, 1, 1},  {0, 1, -1}, {1, 1, 1},
                                         {-1, 1, 1}, {1, 1, -1}, {-1, 1, -1}};
    int open = 0;
    for (const auto& ray : kRays) {
        bool clear = true;
        for (int step = 1; step <= 14 && clear; ++step) {
            const int nx = x + ray[0] * step / ray[1];
            const int ny = y + step;
            const int nz = z + ray[2] * step / ray[1];
            if (nx < 0 || nz < 0 || nx >= kNodes || nz >= kNodes || ny >= grid_.size_y()) {
                break;
            }
            clear = grid_.at(nx, ny, nz) <= 0;
        }
        open += clear ? 1 : 0;
    }
    return static_cast<float>(open) / 13.0F;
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
        const float grid_x = std::clamp(place.x / step + kLead, 0.0F, float{kNodes - 1.001F});
        const float grid_z = std::clamp(place.z / step + kLead, 0.0F, float{kNodes - 1.001F});
        const int x = static_cast<int>(grid_x);
        const int z = static_cast<int>(grid_z);
        const float u = grid_x - static_cast<float>(x);
        const float v = grid_z - static_cast<float>(z);
        const float height = (height_at(x, z) * (1 - u) + height_at(x + 1, z) * u) * (1 - v) +
                             (height_at(x, z + 1) * (1 - u) + height_at(x + 1, z + 1) * u) * v;
        Paint paint{height - (base + place.y), 0, 0, 1};
        if (loose_.size_x() != 0) {
            const float grid_y =
                std::clamp(place.y / step, 0.0F, static_cast<float>(grid_.size_y()) - 1.001F);
            const int y = static_cast<int>(grid_y);
            const float w = grid_y - static_cast<float>(y);
            for (int corner = 0; corner < 8; ++corner) {
                const int dx = corner & 1;
                const int dy = (corner >> 1) & 1;
                const int dz = corner >> 2;
                const float weight =
                    (dx != 0 ? u : 1 - u) * (dy != 0 ? w : 1 - w) * (dz != 0 ? v : 1 - v) / 255.0F;
                paint.loose += weight * static_cast<float>(loose_.at(x + dx, y + dy, z + dz));
                paint.made += weight * static_cast<float>(made_.at(x + dx, y + dy, z + dz));
            }
            if (paint.depth > 0.1F) {
                const Vec3f out = result.mesh.normals[i];
                paint.sky = open_sky(static_cast<int>(grid_x + 0.5F + out.x),
                                     static_cast<int>(grid_y + 0.5F + out.y),
                                     static_cast<int>(grid_z + 0.5F + out.z));
            }
            // Трава не растёт на принесённой земле: всё, что поднялось над
            // нетронутой поверхностью, - насыпь, даже у тонкого края кучи.
            const float raised = std::clamp(-paint.depth / 0.1F, 0.0F, 1.0F);
            if (paint.loose > 0 || paint.made > 0) {
                float& cover = paint.loose >= paint.made ? paint.loose : paint.made;
                cover = std::max(cover, raised);
            }
        }
        result.paint[i] = paint;
    }
}

} // namespace builto::meshing
