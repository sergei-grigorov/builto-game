#include "builto/terrain/tile_streamer.hpp"

#include <algorithm>
#include <cstdlib>
#include <utility>

namespace builto::terrain {
namespace {

/// Уровень накрывает квадрат 8 на 8 своих тайлов. Середина выровнена по двум тайлам, поэтому
/// его граница всегда проходит по границам тайлов следующего уровня.
constexpr std::int64_t kHalfExtent = 4;
constexpr std::int64_t kCentreTiles = 2;

struct Region {
    std::int64_t min_x;
    std::int64_t min_z;

    [[nodiscard]] bool contains(std::int64_t x, std::int64_t z) const noexcept {
        return x >= min_x && x < min_x + 2 * kHalfExtent && z >= min_z &&
               z < min_z + 2 * kHalfExtent;
    }
};

Region region_around(Coord centre_x, Coord centre_z, int level) noexcept {
    const Coord size = tile_size(level);
    return {centre_x / size - kHalfExtent, centre_z / size - kHalfExtent};
}

/// Сдвигает середину уровня за игроком. Запас не даёт ей прыгать туда-обратно, когда игрок
/// топчется на границе: пять восьмых шага вместо половины.
Coord follow(Coord centre, Coord viewer, int level, bool force) noexcept {
    const Coord step = tile_size(level) * kCentreTiles;
    if (!force && std::abs(viewer - centre) * 8 <= step * 5) {
        return centre;
    }
    return floor_div(viewer + step / 2, step) * step;
}

} // namespace

void TileStreamer::set_viewer(Coord x, Coord z) {
    viewer_x_ = x;
    viewer_z_ = z;
    bool moved = !started_;
    for (int level = 0; level < kLevelCount; ++level) {
        Centre& centre = centres_[static_cast<std::size_t>(level)];
        const Centre next{follow(centre.x, x, level, !started_),
                          follow(centre.z, z, level, !started_)};
        moved = moved || next != centre;
        centre = next;
    }
    started_ = true;
    if (moved) {
        rebuild_wanted();
        refresh_visibility();
    }
}

void TileStreamer::rebuild_wanted() {
    for (auto& [key, tile] : tiles_) {
        tile.wanted = false;
    }
    for (int level = 0; level < kLevelCount; ++level) {
        const Centre& centre = centres_[static_cast<std::size_t>(level)];
        const Region region = region_around(centre.x, centre.z, level);
        Region finer{};
        if (level > 0) {
            const Centre& finer_centre = centres_[static_cast<std::size_t>(level - 1)];
            finer = region_around(finer_centre.x, finer_centre.z, level - 1);
        }
        for (std::int64_t x = region.min_x; x < region.min_x + 2 * kHalfExtent; ++x) {
            for (std::int64_t z = region.min_z; z < region.min_z + 2 * kHalfExtent; ++z) {
                if (level > 0 && finer.contains(x * 2, z * 2)) {
                    continue; // Здесь уже есть более подробная земля.
                }
                tiles_[TileKey{level, x, z}].wanted = true;
            }
        }
    }
    std::erase_if(tiles_, [this](const auto& entry) {
        const auto& [key, tile] = entry;
        if (tile.wanted || tile.stage == Stage::kVisible) {
            return false;
        }
        if (tile.stage == Stage::kReady) {
            changes_.discarded.push_back(key);
        }
        return true;
    });

    for (auto& [key, tile] : tiles_) {
        tile.fills_hole =
            tile.stage != Stage::kVisible &&
            std::none_of(tiles_.begin(), tiles_.end(), [&k = key](const auto& other) {
                return other.second.stage == Stage::kVisible && overlaps(other.first, k);
            });
    }
}

std::optional<TileKey> TileStreamer::take_next() {
    const auto rank = [this](const TileKey& key, const Tile& tile) {
        const Coord size = tile_size(key.level);
        const Coord dx = std::abs(key.x * size + size / 2 - viewer_x_);
        const Coord dz = std::abs(key.z * size + size / 2 - viewer_z_);
        return std::pair{!tile.fills_hole, std::max(dx, dz)};
    };
    auto best = tiles_.end();
    for (auto it = tiles_.begin(); it != tiles_.end(); ++it) {
        if (it->second.stage == Stage::kQueued &&
            (best == tiles_.end() ||
             rank(it->first, it->second) < rank(best->first, best->second))) {
            best = it;
        }
    }
    if (best == tiles_.end()) {
        return std::nullopt;
    }
    best->second.stage = Stage::kBuilding;
    return best->first;
}

bool TileStreamer::finish(const TileKey& key) {
    const auto it = tiles_.find(key);
    if (it == tiles_.end() || it->second.stage != Stage::kBuilding) {
        return false;
    }
    it->second.stage = Stage::kReady;
    refresh_visibility();
    return true;
}

void TileStreamer::refresh_visibility() {
    std::vector<TileKey> retired;
    std::vector<TileKey> blockers; // Нужные тайлы, которые показать ещё нельзя.
    std::vector<TileKey> candidates;
    for (const auto& [key, tile] : tiles_) {
        if (!tile.wanted) {
            retired.push_back(key);
        } else if (tile.stage < Stage::kReady) {
            blockers.push_back(key);
        } else if (tile.stage == Stage::kReady) {
            candidates.push_back(key);
        }
    }

    // Старый тайл держится, пока не готова хоть одна его замена. А готовая замена ждёт, если
    // под ней остаётся другой старый тайл. Одно тянет за собой другое, поэтому повторяем, пока
    // список не перестанет меняться: соседние тайлы сменятся в одном кадре.
    const auto touches = [](const TileKey& key, const std::vector<TileKey>& others) {
        return std::any_of(others.begin(), others.end(),
                           [&](const TileKey& other) { return overlaps(key, other); });
    };
    std::vector<TileKey> holding;
    for (bool changed = true; changed;) {
        changed = false;
        const auto kept = std::partition(retired.begin(), retired.end(), [&](const TileKey& key) {
            return !touches(key, blockers);
        });
        if (kept != retired.end()) {
            holding.insert(holding.end(), kept, retired.end());
            retired.erase(kept, retired.end());
            const auto waiting =
                std::partition(candidates.begin(), candidates.end(),
                               [&](const TileKey& key) { return !touches(key, holding); });
            changed = waiting != candidates.end();
            blockers.insert(blockers.end(), waiting, candidates.end());
            candidates.erase(waiting, candidates.end());
        }
    }

    for (const TileKey& key : retired) {
        tiles_.erase(key);
        changes_.removed.push_back(key);
    }
    for (const TileKey& key : candidates) {
        tiles_.at(key).stage = Stage::kVisible;
        changes_.shown.push_back(key);
    }
}

TileStreamer::Changes TileStreamer::take_changes() {
    return std::exchange(changes_, {});
}

bool TileStreamer::settled() const noexcept {
    return started_ && std::all_of(tiles_.begin(), tiles_.end(), [](const auto& entry) {
               return entry.second.wanted && entry.second.stage == Stage::kVisible;
           });
}

} // namespace builto::terrain
