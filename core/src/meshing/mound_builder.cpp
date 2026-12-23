#include "builto/meshing/mound_builder.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <map>
#include <numbers>

namespace builto::meshing {
namespace {

using terrain::Chunk;

constexpr float kNodeStep = 0.25F;
constexpr int kDetail = 3; ///< Во сколько раз сетка показа мельче вокселя.
constexpr float kTileSize = terrain::kTileCells * kNodeStep;
constexpr float kLobeCell = 0.78F; ///< По одному пласту на такую клетку.
constexpr float kLongest = 1.05F;
constexpr float kBin = 0.5F; ///< Клетка, по которой ищем ближние пласты.
constexpr int kBins = static_cast<int>(kTileSize / kBin) + 4;
constexpr float kFootDrop = 0.10F; ///< Тоньше этого слой виден, только если его накрыл пласт.

std::uint32_t scramble(std::int64_t x, std::int64_t z, std::uint32_t salt) noexcept {
    std::uint32_t hash = static_cast<std::uint32_t>(x) * 0x9E3779B1U ^
                         static_cast<std::uint32_t>(z) * 0x85EBCA77U ^ salt * 0xC2B2AE3DU;
    hash = (hash ^ (hash >> 15U)) * 0x2C1B3C6DU;
    hash = (hash ^ (hash >> 12U)) * 0x297A2D39U;
    return hash ^ (hash >> 15U);
}

float share_of(std::uint32_t hash, unsigned shift) noexcept {
    return static_cast<float>((hash >> shift) & 0xFFU) / 255.0F;
}

int bin_of(float place) noexcept {
    return std::clamp(static_cast<int>(std::floor(place / kBin)) + 2, 0, kBins - 1);
}

float smooth(float from, float to, float value) noexcept {
    const float t = std::clamp((value - from) / (to - from), 0.0F, 1.0F);
    return t * t * (3 - 2 * t);
}

} // namespace

bool MoundBuilder::read(const terrain::TerrainSnapshot& snapshot, const terrain::TileKey& key) {
    constexpr auto kCount = static_cast<std::size_t>(kSide) * static_cast<std::size_t>(kSide);
    thick_.assign(kCount, 0);
    base_.assign(kCount, 0);
    known_.assign(kCount, 0);
    origin_x_ = static_cast<float>(key.x) * kTileSize;
    origin_z_ = static_cast<float>(key.z) * kTileSize;
    // Слой в столбце мог лечь на разной высоте. Показываем тот, где земли больше.
    struct Run {
        std::int64_t next = -1'000'000;
        float thickness = 0;
        float base = 0;
    };
    std::vector<Run> open(kCount);
    std::vector<const terrain::TerrainSnapshot::Piece*> pieces;
    for (const terrain::TerrainSnapshot::Piece& piece : snapshot.pieces()) {
        pieces.push_back(&piece);
    }
    std::sort(pieces.begin(), pieces.end(),
              [](const auto* a, const auto* b) { return a->key.y < b->key.y; });
    bool any = false;
    for (const auto* piece : pieces) {
        const terrain::Node low{piece->key.x << Chunk::kBits, piece->key.y << Chunk::kBits,
                                piece->key.z << Chunk::kBits};
        for (std::int64_t i = 0; i < Chunk::kSize; ++i) {
            for (std::int64_t j = 0; j < Chunk::kSize; ++j) {
                const std::int64_t x = low.x + i - key.x * terrain::kTileCells;
                const std::int64_t z = low.z + j - key.z * terrain::kTileCells;
                if (x < -kMargin || z < -kMargin || x > terrain::kTileCells + kMargin ||
                    z > terrain::kTileCells + kMargin) {
                    continue;
                }
                const std::size_t at = index(static_cast<int>(x), static_cast<int>(z));
                Run& run = open[at];
                for (std::int64_t k = 0; k < Chunk::kSize; ++k) {
                    const terrain::Node node{low.x + i, low.y + k, low.z + j};
                    const std::size_t cell = Chunk::index(node);
                    const float loose = static_cast<float>(piece->chunk->loose[cell]) *
                                        (kNodeStep / terrain::kFullCell);
                    if (loose <= 0) {
                        continue;
                    }
                    if (node.y != run.next) {
                        const float firm =
                            static_cast<float>(terrain::fill_of(piece->chunk->dense[cell])) *
                            (kNodeStep / terrain::kFullCell);
                        run.base = (static_cast<float>(node.y) - 0.5F) * kNodeStep + firm;
                        run.thickness = 0;
                    }
                    run.next = node.y + 1;
                    run.thickness += loose;
                    if (run.thickness > thick_[at]) {
                        thick_[at] = run.thickness;
                        base_[at] = run.base;
                        known_[at] = 1;
                        any = true;
                    }
                }
            }
        }
    }
    if (any) {
        spread(snapshot, key);
        place_lobes();
    }
    return any;
}

void MoundBuilder::spread(const terrain::TerrainSnapshot& snapshot, const terrain::TileKey& key) {
    std::map<terrain::Node, const Chunk*> chunks;
    for (const terrain::TerrainSnapshot::Piece& piece : snapshot.pieces()) {
        chunks.emplace(piece.key, piece.chunk.get());
    }
    /// Плотная земля столбца, ближайшая к высоте y сверху вниз.
    const auto firm_near = [&](int x, int z, float y) {
        const std::int64_t node_x = key.x * terrain::kTileCells + x;
        const std::int64_t node_z = key.z * terrain::kTileCells + z;
        const FineHeight natural =
            snapshot.generator().height(node_x * terrain::kVoxelSize, node_z * terrain::kVoxelSize);
        const auto start = static_cast<std::int64_t>(std::lround(y / kNodeStep)) + 2;
        for (std::int64_t level = start; level > start - 10; --level) {
            const terrain::Node node{node_x, level, node_z};
            const auto chunk = chunks.find(Chunk::key_of(node));
            const terrain::Fill fill =
                terrain::fill_of(chunk != chunks.end() ? chunk->second->dense[Chunk::index(node)]
                                                       : terrain::natural_density(natural, level));
            if (fill > 0) {
                return (static_cast<float>(level) - 0.5F +
                        static_cast<float>(fill) / terrain::kFullCell) *
                       kNodeStep;
            }
        }
        return y;
    };
    // Вокруг кучи берём саму землю, потом сглаживаем обе карты.
    for (int ring = 0; ring < 4; ++ring) {
        const std::vector<std::uint8_t> before = known_;
        for (int x = -kMargin; x <= terrain::kTileCells + kMargin; ++x) {
            for (int z = -kMargin; z <= terrain::kTileCells + kMargin; ++z) {
                if (before[index(x, z)] != 0) {
                    continue;
                }
                float sum = 0;
                int count = 0;
                for (int dx = -1; dx <= 1; ++dx) {
                    for (int dz = -1; dz <= 1; ++dz) {
                        if (std::abs(x + dx - terrain::kTileCells / 2) >
                                terrain::kTileCells / 2 + kMargin ||
                            std::abs(z + dz - terrain::kTileCells / 2) >
                                terrain::kTileCells / 2 + kMargin ||
                            before[index(x + dx, z + dz)] == 0) {
                            continue;
                        }
                        sum += base_[index(x + dx, z + dz)] + thick_[index(x + dx, z + dz)];
                        ++count;
                    }
                }
                if (count > 0) {
                    base_[index(x, z)] = firm_near(x, z, sum / static_cast<float>(count));
                    known_[index(x, z)] = 1;
                }
            }
        }
    }
    const std::vector<float> thick = thick_;
    const std::vector<float> base = base_;
    for (int x = 1 - kMargin; x < terrain::kTileCells + kMargin; ++x) {
        for (int z = 1 - kMargin; z < terrain::kTileCells + kMargin; ++z) {
            if (known_[index(x, z)] == 0) {
                continue;
            }
            float sum = 0;
            float top = 0;
            const float here = base[index(x, z)] + thick[index(x, z)];
            float weights = 0;
            for (int dx = -1; dx <= 1; ++dx) {
                for (int dz = -1; dz <= 1; ++dz) {
                    const float weight = static_cast<float>((dx == 0 ? 2 : 1) * (dz == 0 ? 2 : 1));
                    const std::size_t at = index(x + dx, z + dz);
                    sum += weight * thick[at];
                    // Сглаживаем верх кучи, а не землю под ней: у стенки ямы земля уходит вниз
                    // отвесно, а горка лежит на ней ровно. Через край ямы не размываем.
                    if (known_[at] != 0 && std::abs(base[at] + thick[at] - here) < 0.5F) {
                        top += weight * (base[at] + thick[at]);
                        weights += weight;
                    }
                }
            }
            thick_[index(x, z)] = sum / 16;
            base_[index(x, z)] = top / weights - thick_[index(x, z)];
        }
    }
}

MoundBuilder::Layer MoundBuilder::layer_at(float x, float z) const {
    const float nx =
        std::clamp(x / kNodeStep, 1.0F - kMargin, terrain::kTileCells + kMargin - 1.01F);
    const float nz =
        std::clamp(z / kNodeStep, 1.0F - kMargin, terrain::kTileCells + kMargin - 1.01F);
    const int ix = static_cast<int>(std::floor(nx));
    const int iz = static_cast<int>(std::floor(nz));
    const float u = nx - static_cast<float>(ix);
    const float v = nz - static_cast<float>(iz);
    Layer layer;
    float weights = 0;
    for (int corner = 0; corner < 4; ++corner) {
        const int dx = corner & 1;
        const int dz = corner >> 1;
        const float weight = (dx != 0 ? u : 1 - u) * (dz != 0 ? v : 1 - v);
        const std::size_t at = index(ix + dx, iz + dz);
        layer.thickness += weight * thick_[at];
        if (known_[at] != 0) {
            layer.base += weight * base_[at];
            weights += weight;
        }
    }
    if (weights > 0.01F) {
        layer.base /= weights;
        layer.known = true;
    }
    return layer;
}

void MoundBuilder::place_lobes() {
    // Пласты стоят по мировой сетке со случайным сдвигом, поэтому соседние тайлы лепят одно и то
    // же.
    lobes_.clear();
    cover_.resize(static_cast<std::size_t>(kBins * kBins));
    for (std::vector<std::uint16_t>& bin : cover_) {
        bin.clear();
    }
    const float reach = kLongest + kLobeCell;
    const auto first_x = static_cast<std::int64_t>(std::floor((origin_x_ - reach) / kLobeCell));
    const auto first_z = static_cast<std::int64_t>(std::floor((origin_z_ - reach) / kLobeCell));
    const auto count = static_cast<std::int64_t>(std::ceil((kTileSize + 2 * reach) / kLobeCell));
    for (std::int64_t i = first_x; i <= first_x + count; ++i) {
        for (std::int64_t j = first_z; j <= first_z + count; ++j) {
            const std::uint32_t hash = scramble(i, j, 1);
            const float x =
                (static_cast<float>(i) + 0.15F + 0.7F * share_of(hash, 0)) * kLobeCell - origin_x_;
            const float z =
                (static_cast<float>(j) + 0.15F + 0.7F * share_of(hash, 8)) * kLobeCell - origin_z_;
            const float thickness = layer_at(x, z).thickness;
            if (thickness < 0.07F) {
                continue;
            }
            constexpr float kReach = 0.3F;
            const auto top = [&](float px, float pz) {
                const Layer layer = layer_at(px, pz);
                return layer.thickness;
            };
            const Vec2f slope{(top(x - kReach, z) - top(x + kReach, z)) / (2 * kReach),
                              (top(x, z - kReach) - top(x, z + kReach)) / (2 * kReach)};
            const float steep = std::hypot(slope.x, slope.y);
            Lobe lobe;
            lobe.centre = {x, z};
            lobe.down = steep > 0.02F ? Vec2f{slope.x / steep, slope.y / steep} : Vec2f{1, 0};
            const float stretch = smooth(0.1F, 0.5F, steep);
            const float size = 0.50F + 0.16F * share_of(hash, 16);
            lobe.along = std::min(size * (1 + 0.30F * stretch), kLongest);
            lobe.across = size * (1 - 0.10F * stretch);
            lobe.bulge =
                (0.18F + 0.12F * share_of(hash, 24)) * (0.6F + smooth(0, 0.4F, thickness) * 0.4F);
            lobe.tint = share_of(scramble(i, j, 2), 4);
            const auto id = static_cast<std::uint16_t>(lobes_.size());
            lobes_.push_back(lobe);
            for (int bx = bin_of(x - lobe.along); bx <= bin_of(x + lobe.along); ++bx) {
                for (int bz = bin_of(z - lobe.along); bz <= bin_of(z + lobe.along); ++bz) {
                    cover_[static_cast<std::size_t>(bx * kBins + bz)].push_back(id);
                }
            }
        }
    }
}

MoundBuilder::Point MoundBuilder::shape_at(float x, float z) const {
    const Layer layer = layer_at(x, z);
    Point point;
    if (!layer.known) {
        return point;
    }
    const float ground = layer.thickness - kFootDrop * (1 - smooth(0.0F, 0.22F, layer.thickness));
    float best = 0;
    for (const std::uint16_t id : cover_[static_cast<std::size_t>(bin_of(x) * kBins + bin_of(z))]) {
        const Lobe& lobe = lobes_[id];
        const float dx = x - lobe.centre.x;
        const float dz = z - lobe.centre.y;
        const float along = (dx * lobe.down.x + dz * lobe.down.y) / lobe.along;
        const float across = (dz * lobe.down.x - dx * lobe.down.y) / lobe.across;
        // Пласт сползал вниз и набух у нижнего края: сверху пологий, снизу с крутым краем.
        const float inside = 1 - along * along - across * across;
        const float height = inside * lobe.bulge * (1 + 0.55F * along);
        if (inside > 0 && height > best) {
            best = height;
            point.tint = std::clamp(0.30F * lobe.tint + 0.35F - 0.42F * along, 0.0F, 0.98F);
        }
    }
    point.height = ground + best;
    return point;
}

float MoundBuilder::shadow_at(float x, float z) const {
    return smooth(-0.11F, -0.03F, shape_at(x, z).height);
}

void MoundBuilder::build(float origin_y, Ribbon& result) {
    constexpr int kCells = terrain::kTileCells * kDetail;
    constexpr int kRow = kCells + 3; // Узел запаса с каждой стороны: по нему считаем нормали.
    constexpr float kStep = kNodeStep / kDetail;
    const auto at = [](int x, int z) {
        return static_cast<std::size_t>(x + 1) * static_cast<std::size_t>(kRow) +
               static_cast<std::size_t>(z + 1);
    };
    std::vector<Point> points(static_cast<std::size_t>(kRow) * static_cast<std::size_t>(kRow));
    for (int x = -1; x <= kCells + 1; ++x) {
        for (int z = -1; z <= kCells + 1; ++z) {
            points[at(x, z)] =
                shape_at(static_cast<float>(x) * kStep, static_cast<float>(z) * kStep);
        }
    }
    // Край кучи поднимается круто и скругляется, как у лепёшки, а не сходит на нет.
    const auto rise = [](float height) {
        const float h = std::max(height, 0.0F);
        return std::sqrt(h * (h + 0.16F));
    };
    std::vector<std::int32_t> node_vertex(points.size(), -1);
    std::vector<std::int32_t> edge_vertex(points.size() * 2, -1);
    const auto add = [&](float x, float z, float height, float tint) {
        const float gx = (shape_at(x + kStep / 2, z).height - shape_at(x - kStep / 2, z).height);
        const float gz = (shape_at(x, z + kStep / 2).height - shape_at(x, z - kStep / 2).height);
        const float h = std::max(height, 0.004F);
        const float gain = (2 * h + 0.16F) / (2 * std::sqrt(h * (h + 0.16F)));
        result.mesh.positions.push_back({x, layer_at(x, z).base + rise(height) - origin_y, z});
        result.mesh.normals.push_back(normalized(Vec3f{-gx * gain / kStep, 1, -gz * gain / kStep}));
        result.uv.push_back({tint, std::min(height, 1.0F)});
        return static_cast<std::int32_t>(result.mesh.positions.size() - 1);
    };
    const auto node = [&](int x, int z) {
        std::int32_t& vertex = node_vertex[at(x, z)];
        if (vertex < 0) {
            const Point& point = points[at(x, z)];
            vertex = add(static_cast<float>(x) * kStep, static_cast<float>(z) * kStep, point.height,
                         point.tint);
        }
        return vertex;
    };
    const auto edge = [&](int x, int z, int axis) {
        std::int32_t& vertex = edge_vertex[at(x, z) * 2 + static_cast<std::size_t>(axis)];
        if (vertex < 0) {
            const Point& a = points[at(x, z)];
            const Point& b = points[axis == 0 ? at(x + 1, z) : at(x, z + 1)];
            const float share = std::clamp(a.height / (a.height - b.height), 0.0F, 1.0F);
            vertex = add((static_cast<float>(x) + (axis == 0 ? share : 0)) * kStep,
                         (static_cast<float>(z) + (axis == 1 ? share : 0)) * kStep, 0,
                         a.height > 0 ? a.tint : b.tint);
        }
        return vertex;
    };
    for (int x = 0; x < kCells; ++x) {
        for (int z = 0; z < kCells; ++z) {
            const std::array<std::array<int, 2>, 4> corner{
                {{x, z}, {x + 1, z}, {x + 1, z + 1}, {x, z + 1}}};
            const std::array<std::array<int, 3>, 4> side{
                {{x, z, 0}, {x + 1, z, 1}, {x, z + 1, 0}, {x, z, 1}}};
            std::array<std::int32_t, 8> ring{};
            std::size_t count = 0;
            for (std::size_t i = 0; i < 4; ++i) {
                const bool here = points[at(corner[i][0], corner[i][1])].height > 0;
                const auto& next = corner[(i + 1) % 4];
                const bool there = points[at(next[0], next[1])].height > 0;
                if (here) {
                    ring[count++] = node(corner[i][0], corner[i][1]);
                }
                if (here != there) {
                    ring[count++] = edge(side[i][0], side[i][1], side[i][2]);
                }
            }
            if (count < 3) {
                continue;
            }
            // Через край ямы пласт не натягиваем.
            float lowest = 1e9F;
            float highest = -1e9F;
            for (std::size_t i = 0; i < count; ++i) {
                const float y = result.mesh.positions[static_cast<std::size_t>(ring[i])].y;
                lowest = std::min(lowest, y);
                highest = std::max(highest, y);
            }
            if (highest - lowest > 0.6F) {
                continue;
            }
            for (std::size_t i = 1; i + 1 < count; ++i) {
                for (const std::int32_t vertex : {ring[0], ring[i], ring[i + 1]}) {
                    result.mesh.indices.push_back(static_cast<std::uint32_t>(vertex));
                }
            }
        }
    }
    add_clods(origin_y, result);
}

void MoundBuilder::add_clods(float origin_y, Ribbon& result) const {
    constexpr float kCell = 0.55F;
    const auto first_x = static_cast<std::int64_t>(std::floor(origin_x_ / kCell)) - 1;
    const auto first_z = static_cast<std::int64_t>(std::floor(origin_z_ / kCell)) - 1;
    const auto count = static_cast<std::int64_t>(kTileSize / kCell) + 3;
    for (std::int64_t i = first_x; i <= first_x + count; ++i) {
        for (std::int64_t j = first_z; j <= first_z + count; ++j) {
            const std::uint32_t hash = scramble(i, j, 3);
            const float x = (static_cast<float>(i) + share_of(hash, 0)) * kCell - origin_x_;
            const float z = (static_cast<float>(j) + share_of(hash, 8)) * kCell - origin_z_;
            if (x < 0 || z < 0 || x >= kTileSize || z >= kTileSize) {
                continue; // Этот ком кладёт соседний тайл.
            }
            const Point point = shape_at(x, z);
            const Layer layer = layer_at(x, z);
            const float luck = share_of(hash, 16);
            const float size = share_of(hash, 24);
            // Крупные лежат на куче и у подошвы, рядом на траве - только мелочь.
            const bool on_heap = point.height > 0.05F && luck < 0.12F;
            const bool beside = !on_heap && layer.known && layer.thickness < 0.05F && luck < 0.03F;
            if (!on_heap && !beside) {
                continue;
            }
            const float radius = on_heap ? 0.11F + 0.10F * size : 0.045F + 0.05F * size;
            const float h = std::max(point.height, 0.0F);
            const float y = layer.base + std::sqrt(h * (h + 0.16F)) + radius * 0.55F;
            add_ball({x, y - origin_y, z}, radius, scramble(i, j, 4), result);
        }
    }
}

void MoundBuilder::add_ball(Vec3f centre, float radius, std::uint32_t seed, Ribbon& result) {
    constexpr int kRings = 6;
    constexpr int kSides = 10;
    const float a = share_of(seed, 0) * 6;
    const float b = share_of(seed, 8) * 6;
    const float tint = 1.3F + 0.4F * share_of(seed, 16);
    const auto first = static_cast<std::uint32_t>(result.mesh.positions.size());
    for (int ring = 0; ring <= kRings; ++ring) {
        const float up = std::numbers::pi_v<float> * static_cast<float>(ring) / kRings;
        for (int side = 0; side < kSides; ++side) {
            const float turn = 2 * std::numbers::pi_v<float> * static_cast<float>(side) / kSides;
            const Vec3f way{std::sin(up) * std::cos(turn), std::cos(up),
                            std::sin(up) * std::sin(turn)};
            const float lump = 1 + 0.11F * std::sin(way.x * 2.6F + a) +
                               0.09F * std::sin(way.z * 2.9F + b) + 0.06F * std::sin(way.y * 3 + a);
            result.mesh.positions.push_back(
                centre + Vec3f{way.x * lump, way.y * lump * 0.86F, way.z * lump} * radius);
            result.mesh.normals.push_back(way);
            result.uv.push_back({tint, 1});
        }
    }
    for (int ring = 0; ring < kRings; ++ring) {
        for (int side = 0; side < kSides; ++side) {
            const auto here = first + static_cast<std::uint32_t>(ring * kSides + side);
            const auto next =
                first + static_cast<std::uint32_t>(ring * kSides + (side + 1) % kSides);
            const auto low = static_cast<std::uint32_t>(kSides);
            for (const std::uint32_t vertex :
                 {here, next + low, next, here, here + low, next + low}) {
                result.mesh.indices.push_back(vertex);
            }
        }
    }
}

} // namespace builto::meshing
