#include "builto/terrain/terrain_store.hpp"

namespace builto::terrain {
namespace {

/// На сколько узлов вокруг изменённой земли сглаживается поверхность.
constexpr std::int64_t kSoftReach = 2;
/// Веса размытия вдоль трёх осей в сумме.
constexpr std::int64_t kSoftWeights = 16 * 16 * 16;

// Вся земля, рыхлая и утрамбованная размываются вместе, тремя полями одного числа: в каждом не
// больше полной ячейки, умноженной на веса, а это 20 бит.
constexpr int kFieldBits = 21;
static_assert((std::int64_t{kFullCell} * kSoftWeights) >> kFieldBits == 0);

constexpr std::uint64_t pack(Fill all, Fill crumbs, Fill packed_down) noexcept {
    return static_cast<std::uint64_t>(all) | static_cast<std::uint64_t>(crumbs) << kFieldBits |
           static_cast<std::uint64_t>(packed_down) << (2 * kFieldBits);
}

constexpr std::int64_t unpack(std::uint64_t value, int index) noexcept {
    return static_cast<std::int64_t>((value >> (index * kFieldBits)) &
                                     ((std::uint64_t{1} << kFieldBits) - 1));
}

/// Доля покрытия в байте: полное, когда земли рядом набралось full_share процентов ячейки.
constexpr std::uint8_t cover(std::int64_t blurred, std::int64_t full_share) noexcept {
    const std::int64_t full = kFullCell * kSoftWeights * full_share / 100;
    return static_cast<std::uint8_t>(std::min<std::int64_t>(blurred * 255 / full, 255));
}

} // namespace

FineHeight TerrainStore::natural_height(std::int64_t x, std::int64_t z) const {
    constexpr std::int64_t kMask = Chunk::kSize - 1;
    std::unique_ptr<Heights>& patch = heights_[{x >> Chunk::kBits, 0, z >> Chunk::kBits}];
    if (patch == nullptr) {
        patch = std::make_unique<Heights>();
        const std::int64_t base_x = x & ~kMask;
        const std::int64_t base_z = z & ~kMask;
        for (std::int64_t i = 0; i < Chunk::kSize; ++i) {
            for (std::int64_t j = 0; j < Chunk::kSize; ++j) {
                (*patch)[static_cast<std::size_t>(i * Chunk::kSize + j)] =
                    generator_.height((base_x + i) * kVoxelSize, (base_z + j) * kVoxelSize);
            }
        }
    }
    return (*patch)[static_cast<std::size_t>((x & kMask) * Chunk::kSize + (z & kMask))];
}

const Chunk* TerrainStore::find(Node key) const {
    if (last_chunk_ != nullptr && key == last_key_) {
        return last_chunk_;
    }
    const auto it = chunks_.find(key);
    if (it == chunks_.end()) {
        return nullptr;
    }
    last_key_ = key;
    last_chunk_ = it->second.get();
    return last_chunk_;
}

Chunk& TerrainStore::edit(Node key) {
    std::shared_ptr<Chunk>& chunk = chunks_[key];
    if (chunk == nullptr) {
        chunk = std::make_shared<Chunk>();
        const Node base{key.x << Chunk::kBits, key.y << Chunk::kBits, key.z << Chunk::kBits};
        for (std::int64_t x = base.x; x < base.x + Chunk::kSize; ++x) {
            for (std::int64_t z = base.z; z < base.z + Chunk::kSize; ++z) {
                const FineHeight height = natural_height(x, z);
                for (std::int64_t y = base.y; y < base.y + Chunk::kSize; ++y) {
                    const std::size_t index = Chunk::index({x, y, z});
                    chunk->dense[index] = natural_density(height, y);
                    chunk->field[index] = chunk->dense[index];
                }
            }
        }
    } else if (chunk.use_count() > 1) {
        chunk = std::make_shared<Chunk>(*chunk); // Прежний ещё читает фоновый поток.
    }
    last_key_ = key;
    last_chunk_ = chunk.get();
    return *chunk;
}

Density TerrainStore::dense(Node node) const {
    const Chunk* chunk = find(Chunk::key_of(node));
    return chunk != nullptr ? chunk->dense[Chunk::index(node)]
                            : natural_density(natural_height(node.x, node.z), node.y);
}

Fill TerrainStore::loose(Node node) const {
    const Chunk* chunk = find(Chunk::key_of(node));
    return chunk != nullptr ? chunk->loose[Chunk::index(node)] : 0;
}

bool TerrainStore::made(Node node) const {
    const Chunk* chunk = find(Chunk::key_of(node));
    return chunk != nullptr && chunk->made[Chunk::index(node)] != 0;
}

Density TerrainStore::field(Node node) const {
    const Chunk* chunk = find(Chunk::key_of(node));
    return chunk != nullptr ? chunk->field[Chunk::index(node)]
                            : natural_density(natural_height(node.x, node.z), node.y);
}

void TerrainStore::set_dense(Node node, Density value) {
    edit(Chunk::key_of(node)).dense[Chunk::index(node)] = value;
    touch(node);
}

void TerrainStore::set_loose(Node node, Fill value) {
    edit(Chunk::key_of(node)).loose[Chunk::index(node)] = static_cast<std::uint16_t>(value);
    touch(node);
}

void TerrainStore::set_made(Node node) {
    edit(Chunk::key_of(node)).made[Chunk::index(node)] = 1;
    touch(node);
}

void TerrainStore::touch(Node node) {
    // Поверхность в узле зависит от соседей, поэтому изменение задевает их всех, даже за краем
    // куска.
    const NodeBox reach = NodeBox::around(node, kSoftReach);
    const Node first = Chunk::key_of(reach.min);
    const Node last = Chunk::key_of(reach.max);
    for (std::int64_t x = first.x; x <= last.x; ++x) {
        for (std::int64_t y = first.y; y <= last.y; ++y) {
            for (std::int64_t z = first.z; z <= last.z; ++z) {
                const Node base{x << Chunk::kBits, y << Chunk::kBits, z << Chunk::kBits};
                constexpr std::int64_t kLast = Chunk::kSize - 1;
                const Node low{std::max(reach.min.x, base.x), std::max(reach.min.y, base.y),
                               std::max(reach.min.z, base.z)};
                const Node high{std::min(reach.max.x, base.x + kLast),
                                std::min(reach.max.y, base.y + kLast),
                                std::min(reach.max.z, base.z + kLast)};
                const auto [it, added] = dirty_.try_emplace({x, y, z}, NodeBox{low, high});
                if (!added) {
                    it->second.include(low);
                    it->second.include(high);
                }
            }
        }
    }
}

void TerrainStore::refresh() {
    for (const auto& [key, box] : dirty_) {
        recompute(key, box);
        changed_.push_back(box);
    }
    dirty_.clear();
}

void TerrainStore::recompute(Node key, const NodeBox& box) {
    // Поверхность проводим по доле земли в ячейках, размытой по пяти соседям вдоль каждой оси.
    // Углы и заусенцы скругляются, а ровные места и пологие склоны остаются где были.
    const std::int64_t size_x = box.max.x - box.min.x + 1 + 2 * kSoftReach;
    const std::int64_t size_y = box.max.y - box.min.y + 1 + 2 * kSoftReach;
    const std::int64_t size_z = box.max.z - box.min.z + 1 + 2 * kSoftReach;
    soft_.resize(static_cast<std::size_t>(size_x * size_y * size_z));
    changed_cells_.assign(soft_.size(), 0);
    const std::int64_t stride_x = size_y * size_z;
    const std::int64_t stride_z = size_y;
    std::size_t next = 0;
    for (std::int64_t x = box.min.x - kSoftReach; x <= box.max.x + kSoftReach; ++x) {
        for (std::int64_t z = box.min.z - kSoftReach; z <= box.max.z + kSoftReach; ++z) {
            const FineHeight height = natural_height(x, z);
            for (std::int64_t y = box.min.y - kSoftReach; y <= box.max.y + kSoftReach; ++y) {
                const Node node{x, y, z};
                const Density natural = natural_density(height, y);
                const Chunk* chunk = find(Chunk::key_of(node));
                const std::size_t index = Chunk::index(node);
                const Density firm = chunk != nullptr ? chunk->dense[index] : natural;
                const Fill crumbs = chunk != nullptr ? chunk->loose[index] : 0;
                const bool packed_down = chunk != nullptr && chunk->made[index] != 0;
                soft_[next] = pack(fill_of(firm) + crumbs, crumbs, packed_down ? fill_of(firm) : 0);
                changed_cells_[next] = firm != natural || crumbs > 0 || packed_down ? 1 : 0;
                ++next;
            }
        }
    }

    // Размываем вдоль каждой оси по очереди, края запаса не трогаем: они нужны только соседям.
    const auto blur = [&](std::int64_t stride, const Node& low, const Node& high) {
        blurred_ = soft_;
        reached_ = changed_cells_;
        for (std::int64_t x = low.x; x < high.x; ++x) {
            for (std::int64_t z = low.z; z < high.z; ++z) {
                std::int64_t at = x * stride_x + z * stride_z + low.y;
                for (std::int64_t y = low.y; y < high.y; ++y, ++at) {
                    const std::uint64_t* v = soft_.data() + at;
                    blurred_[static_cast<std::size_t>(at)] =
                        v[-2 * stride] + 4 * v[-stride] + 6 * v[0] + 4 * v[stride] + v[2 * stride];
                    const std::uint8_t* c = changed_cells_.data() + at;
                    reached_[static_cast<std::size_t>(at)] = static_cast<std::uint8_t>(
                        c[-2 * stride] | c[-stride] | c[0] | c[stride] | c[2 * stride]);
                }
            }
        }
        std::swap(soft_, blurred_);
        std::swap(changed_cells_, reached_);
    };
    constexpr std::int64_t kR = kSoftReach;
    blur(1, {0, kR, 0}, {size_x, size_y - kR, size_z});
    blur(stride_z, {0, kR, kR}, {size_x, size_y - kR, size_z - kR});
    blur(stride_x, {kR, kR, kR}, {size_x - kR, size_y - kR, size_z - kR});

    Chunk& chunk = edit(key);
    for (std::int64_t x = kR; x < size_x - kR; ++x) {
        for (std::int64_t z = kR; z < size_z - kR; ++z) {
            for (std::int64_t y = kR; y < size_y - kR; ++y) {
                const auto at = static_cast<std::size_t>(x * stride_x + z * stride_z + y);
                const Node node{box.min.x + x - kR, box.min.y + y - kR, box.min.z + z - kR};
                const std::size_t index = Chunk::index(node);
                // Размытие делает переход в 183/64 раза положе. Возвращаем ему крутизну, чтобы
                // число осталось расстоянием и сошлось с нетронутой землёй вокруг.
                constexpr std::int64_t kScale = 183 * (kDensityPerVoxel / kFullCell);
                const std::uint64_t soft = soft_[at];
                const std::int64_t excess =
                    unpack(soft, 0) - std::int64_t{kFullCell / 2} * kSoftWeights;
                if (changed_cells_[at] == 0) {
                    chunk.field[index] = chunk.dense[index];
                } else {
                    auto value =
                        static_cast<Density>(floor_div(excess * kScale, 64 * kSoftWeights));
                    if (soft >> kFieldBits == 0) {
                        // Ничего не насыпали - значит, земля могла только убыть: у края ямы трава
                        // не поднимается.
                        value = std::min(
                            value, natural_density(natural_height(node.x, node.z), node.y));
                    }
                    chunk.field[index] = value;
                }
                chunk.loose_cover[index] = cover(unpack(soft, 1), 12);
                chunk.made_cover[index] = cover(unpack(soft, 2), 40);
            }
        }
    }
}

std::vector<NodeBox> TerrainStore::take_changed() {
    return std::exchange(changed_, {});
}

TerrainSnapshot TerrainStore::snapshot(const NodeBox& box) const {
    std::vector<TerrainSnapshot::Piece> pieces;
    const Node first = Chunk::key_of(box.min);
    const Node last = Chunk::key_of(box.max);
    const std::int64_t volume =
        (last.x - first.x + 1) * (last.y - first.y + 1) * (last.z - first.z + 1);
    // Большой далёкий тайл проще сверить со списком изменений, чем обходить весь его объём.
    if (static_cast<std::int64_t>(chunks_.size()) < volume) {
        for (const auto& [key, chunk] : chunks_) {
            if (key.x >= first.x && key.x <= last.x && key.y >= first.y && key.y <= last.y &&
                key.z >= first.z && key.z <= last.z) {
                pieces.push_back({key, chunk});
            }
        }
    } else {
        for (std::int64_t x = first.x; x <= last.x; ++x) {
            for (std::int64_t y = first.y; y <= last.y; ++y) {
                for (std::int64_t z = first.z; z <= last.z; ++z) {
                    if (const auto it = chunks_.find({x, y, z}); it != chunks_.end()) {
                        pieces.push_back({it->first, it->second});
                    }
                }
            }
        }
    }
    return {generator_, std::move(pieces)};
}

} // namespace builto::terrain
