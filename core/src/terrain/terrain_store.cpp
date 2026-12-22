#include "builto/terrain/terrain_store.hpp"

namespace builto::terrain {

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

void TerrainStore::touch(Node node) {
    // Поверхность в узле зависит от соседей, поэтому изменение задевает их всех, даже за краем
    // куска.
    const NodeBox reach = NodeBox::around(node, 1);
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
    // Сначала собираем землю участка с запасом в один узел, потом считаем поверхность.
    const std::int64_t size_x = box.max.x - box.min.x + 3;
    const std::int64_t size_y = box.max.y - box.min.y + 3;
    const std::int64_t size_z = box.max.z - box.min.z + 3;
    std::vector<Fill> occupied_cells(static_cast<std::size_t>(size_x * size_y * size_z));
    std::vector<std::uint8_t> has_loose(occupied_cells.size());
    const auto at = [&](std::int64_t x, std::int64_t y, std::int64_t z) {
        return static_cast<std::size_t>((x * size_z + z) * size_y + y);
    };
    for (std::int64_t x = 0; x < size_x; ++x) {
        for (std::int64_t z = 0; z < size_z; ++z) {
            for (std::int64_t y = 0; y < size_y; ++y) {
                const Node node{box.min.x + x - 1, box.min.y + y - 1, box.min.z + z - 1};
                const Fill crumbs = loose(node);
                occupied_cells[at(x, y, z)] = fill_of(dense(node)) + crumbs;
                has_loose[at(x, y, z)] = crumbs > 0 ? 1 : 0;
            }
        }
    }

    Chunk& chunk = edit(key);
    for (std::int64_t x = 1; x < size_x - 1; ++x) {
        for (std::int64_t z = 1; z < size_z - 1; ++z) {
            for (std::int64_t y = 1; y < size_y - 1; ++y) {
                // Рядом с рыхлой землёй поверхность сглаживается по 27 соседним ячейкам: куча
                // выходит округлой, а не ступеньками. Плоские места от этого не меняются.
                Fill sum = 0;
                unsigned near_loose = 0;
                for (std::int64_t dx = -1; dx <= 1; ++dx) {
                    for (std::int64_t dz = -1; dz <= 1; ++dz) {
                        const std::size_t middle = at(x + dx, y, z + dz);
                        const int weight = (dx == 0 ? 2 : 1) * (dz == 0 ? 2 : 1);
                        sum += weight * (occupied_cells[middle - 1] + 2 * occupied_cells[middle] +
                                         occupied_cells[middle + 1]);
                        near_loose |= static_cast<unsigned>(
                            has_loose[middle - 1] | has_loose[middle] | has_loose[middle + 1]);
                    }
                }
                const Node node{box.min.x + x - 1, box.min.y + y - 1, box.min.z + z - 1};
                const std::size_t index = Chunk::index(node);
                constexpr int kWeights = 64;
                constexpr int kScale = kDensityPerVoxel / kFullCell;
                chunk.field[index] =
                    near_loose != 0
                        ? static_cast<Density>((sum - kWeights * kFullCell / 2) * kScale / kWeights)
                        : chunk.dense[index];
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
