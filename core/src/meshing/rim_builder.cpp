#include "builto/meshing/rim_builder.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace builto::meshing {
namespace {

/// Рисунок дёрна повторяется через столько метров.
constexpr float kTurfPeriod = 1.9F;
/// Складки между фестонами на рисунке, в долях повтора. Лента начинается и кончается в складке,
/// поэтому на границе тайлов фестоны не режутся.
constexpr std::array<float, 7> kFolds{0.0F, 0.078F, 0.160F, 0.276F, 0.405F, 0.674F, 0.788F};
constexpr float kShortest = 0.7F; ///< Колечки короче не рисуем.

float length(Vec2f v) noexcept {
    return std::hypot(v.x, v.y);
}

Vec2f unit(Vec2f v) noexcept {
    const float size = std::max(length(v), 1e-6F);
    return {v.x / size, v.y / size};
}

/// Случайное число от 0 до 1, одно и то же для одного места мира.
float chance(float x, float z) noexcept {
    auto hash = static_cast<std::uint32_t>(std::lround(x * 16)) * 0x9E3779B1U ^
                static_cast<std::uint32_t>(std::lround(z * 16)) * 0x85EBCA77U;
    hash = (hash ^ (hash >> 15U)) * 0x2C1B3C6DU;
    hash = (hash ^ (hash >> 12U)) * 0x297A2D39U;
    return static_cast<float>((hash ^ (hash >> 15U)) & 0xFFFFU) / 65536.0F;
}

float nearest_fold(float u) noexcept {
    const float whole = std::floor(u);
    float best = whole + 1;
    for (const float fold : kFolds) {
        if (std::abs(whole + fold - u) < std::abs(best - u)) {
            best = whole + fold;
        }
    }
    return best;
}

} // namespace

void RimMap::reset(int new_cells, float new_step) {
    cells = new_cells;
    step = new_step;
    const auto count = static_cast<std::size_t>(side()) * static_cast<std::size_t>(side());
    value.assign(count, 0);
    height.assign(count, 0);
    bare.assign(count, 0);
}

void RimBuilder::trace(const RimMap& map) {
    // Номер ребра сетки: чётные вдоль x, нечётные вдоль z.
    lines_.clear();
    const int nodes = map.cells + 1;
    const auto edge = [nodes](int x, int z, int axis) { return (x * nodes + z) * 2 + axis; };
    next_.assign(static_cast<std::size_t>(nodes) * static_cast<std::size_t>(nodes) * 2, -1);
    std::vector<std::uint8_t> entered(next_.size(), 0);
    const auto value = [&map](int x, int z) { return map.value[map.index(x, z)]; };
    for (int x = 0; x < map.cells; ++x) {
        for (int z = 0; z < map.cells; ++z) {
            // Обход клетки по кругу. Внутреннее всегда остаётся с одной стороны линии.
            const std::array<float, 4> corner{value(x, z), value(x + 1, z), value(x + 1, z + 1),
                                              value(x, z + 1)};
            const std::array<int, 4> side{edge(x, z, 0), edge(x + 1, z, 1), edge(x, z + 1, 0),
                                          edge(x, z, 1)};
            std::array<int, 2> leave{-1, -1};
            std::array<int, 2> enter{-1, -1};
            std::size_t leaves = 0;
            std::size_t enters = 0;
            for (std::size_t i = 0; i < 4; ++i) {
                const bool from = corner[i] > 0;
                const bool to = corner[(i + 1) % 4] > 0;
                if (from && !to) {
                    leave[leaves++] = side[i];
                } else if (!from && to) {
                    enter[enters++] = side[i];
                }
            }
            if (leaves == 0) {
                continue;
            }
            // Две линии в клетке: соединяем так, чтобы внутреннее в середине слилось или нет.
            const bool joined = corner[0] + corner[1] + corner[2] + corner[3] > 0;
            const bool swap = leaves == 2 && (joined == (corner[0] > 0));
            for (std::size_t i = 0; i < leaves; ++i) {
                const int to = enter[swap ? 1 - i : i];
                next_[static_cast<std::size_t>(leave[i])] = to;
                entered[static_cast<std::size_t>(to)] = 1;
            }
        }
    }

    const auto spot_at = [&](int id) {
        const int x = id / 2 / nodes;
        const int z = id / 2 % nodes;
        const bool along_z = (id & 1) != 0;
        const float a = value(x, z);
        const float b = along_z ? value(x, z + 1) : value(x + 1, z);
        const float share = std::clamp(a / (a - b), 0.0F, 1.0F);
        Spot spot;
        spot.place = {(static_cast<float>(x) + (along_z ? 0 : share)) * map.step,
                      (static_cast<float>(z) + (along_z ? share : 0)) * map.step};
        return spot;
    };
    const auto follow = [&](int start, bool closed) {
        Line line;
        line.closed = closed;
        for (int id = start; id >= 0;) {
            line.spots.push_back(spot_at(id));
            const int following = next_[static_cast<std::size_t>(id)];
            next_[static_cast<std::size_t>(id)] = -1;
            id = following;
            if (closed && id == start) {
                break;
            }
        }
        if (line.spots.size() >= 3) {
            lines_.push_back(std::move(line));
        }
    };
    // Сначала линии, которые входят с края тайла, потом замкнутые.
    for (const bool closed : {false, true}) {
        for (std::size_t id = 0; id < next_.size(); ++id) {
            if (next_[id] >= 0 && (closed || entered[id] == 0)) {
                follow(static_cast<int>(id), closed);
            }
        }
    }
}

void RimBuilder::smooth(Line& line) const {
    std::vector<Spot>& spots = line.spots;
    const std::size_t count = spots.size();
    for (int pass = 0; pass < 3; ++pass) {
        const std::vector<Spot> before = spots;
        for (std::size_t i = 0; i < count; ++i) {
            if (!line.closed && (i == 0 || i + 1 == count)) {
                continue; // Концы общие с соседним тайлом.
            }
            const Vec2f a = before[(i + count - 1) % count].place;
            const Vec2f b = before[(i + 1) % count].place;
            spots[i].place = {(a.x + 2 * before[i].place.x + b.x) / 4,
                              (a.y + 2 * before[i].place.y + b.y) / 4};
        }
    }
    // Слишком частые точки не нужны.
    std::vector<Spot> kept{spots.front()};
    for (std::size_t i = 1; i < count; ++i) {
        const Vec2f last = kept.back().place;
        const Vec2f here = spots[i].place;
        if (length({here.x - last.x, here.y - last.y}) >= 0.07F) {
            kept.push_back(spots[i]);
        } else if (!line.closed && i + 1 == count) {
            (kept.size() > 1 ? kept.back() : kept.emplace_back()) = spots[i];
        }
    }
    spots = std::move(kept);
}

void RimBuilder::measure(const RimMap& map, Line& line) const {
    const auto sample = [&map](Vec2f place, auto&& at_node) {
        const float x = std::clamp(place.x / map.step, 0.0F, static_cast<float>(map.cells));
        const float z = std::clamp(place.y / map.step, 0.0F, static_cast<float>(map.cells));
        const int ix = std::min(static_cast<int>(x), map.cells - 1);
        const int iz = std::min(static_cast<int>(z), map.cells - 1);
        const float u = x - static_cast<float>(ix);
        const float v = z - static_cast<float>(iz);
        return (at_node(ix, iz) * (1 - u) + at_node(ix + 1, iz) * u) * (1 - v) +
               (at_node(ix, iz + 1) * (1 - u) + at_node(ix + 1, iz + 1) * u) * v;
    };
    const auto value = [&map](int x, int z) { return map.value[map.index(x, z)]; };
    float along = 0;
    for (std::size_t i = 0; i < line.spots.size(); ++i) {
        Spot& spot = line.spots[i];
        const float dx = sample(
            spot.place, [&](int x, int z) { return value(x + 1, z) - value(x - 1, z); });
        const float dz = sample(
            spot.place, [&](int x, int z) { return value(x, z + 1) - value(x, z - 1); });
        spot.outward = unit({-dx, -dz});
        spot.height =
            sample(spot.place, [&](int x, int z) { return map.height[map.index(x, z)]; });
        const auto height = [&map](int x, int z) { return map.height[map.index(x, z)]; };
        const float hx = sample(
            spot.place, [&](int x, int z) { return height(x + 1, z) - height(x - 1, z); });
        const float hz = sample(
            spot.place, [&](int x, int z) { return height(x, z + 1) - height(x, z - 1); });
        spot.rise = (hx * spot.outward.x + hz * spot.outward.y) / (2 * map.step);
        spot.bare = sample(spot.place, [&](int x, int z) { return map.bare[map.index(x, z)]; });
        if (i > 0) {
            const Vec2f last = line.spots[i - 1].place;
            along += length({spot.place.x - last.x, spot.place.y - last.y});
        }
        spot.along = along;
    }
}

void RimBuilder::add_quads(std::size_t first, std::size_t count, std::size_t ribs, bool closed,
                           Mesh& mesh) {
    const auto add = [&mesh](std::size_t a, std::size_t b, std::size_t c) {
        // Обход выбираем по нормали: лицевая сторона смотрит туда же.
        const Vec3f p = mesh.positions[a];
        const Vec3f u = mesh.positions[b] - p;
        const Vec3f v = mesh.positions[c] - p;
        if (dot(cross(u, v), mesh.normals[a] + mesh.normals[b] + mesh.normals[c]) > 0) {
            std::swap(b, c);
        }
        for (const std::size_t vertex : {a, b, c}) {
            mesh.indices.push_back(static_cast<std::uint32_t>(vertex));
        }
    };
    for (std::size_t i = 0; i + (closed ? 0 : 1) < count; ++i) {
        const std::size_t here = first + i * ribs;
        const std::size_t there = first + (i + 1) % count * ribs;
        for (std::size_t rib = 0; rib + 1 < ribs; ++rib) {
            add(here + rib, there + rib, here + rib + 1);
            add(there + rib, there + rib + 1, here + rib + 1);
        }
    }
}

namespace {

/// Поставить поперечину ленты: точки сечения и нормали к нему.
template <typename Ribs>
void place_ribs(const Ribs& ribs, Vec2f place, Vec2f outward, float height, float rise, float u,
                Ribbon& result) {
    const std::size_t count = ribs.size();
    for (std::size_t i = 0; i < count; ++i) {
        const auto& before = ribs[i > 0 ? i - 1 : 0];
        const auto& after = ribs[std::min(i + 1, count - 1)];
        const float out = after.out - before.out;
        const Vec2f slope = unit({out, after.up - before.up + out * rise});
        result.mesh.positions.push_back({place.x + outward.x * ribs[i].out, 
                                         height + ribs[i].out * rise + ribs[i].up,
                                         place.y + outward.y * ribs[i].out});
        result.mesh.normals.push_back({outward.x * -slope.y, slope.x, outward.y * -slope.y});
        result.uv.push_back({u, ribs[i].across});
    }
}

} // namespace

void RimBuilder::build_turf(const RimMap& map, Vec2f origin, Ribbon& result) {
    result.clear();
    trace(map);
    for (Line& line : lines_) {
        smooth(line);
        measure(map, line);
        std::vector<Spot>& spots = line.spots;
        if (line.closed) { // Кольцо замыкаем отдельной точкой: рисунок не идёт назад.
            Spot last = spots.front();
            last.along = spots.back().along + length({last.place.x - spots.back().place.x,
                                                      last.place.y - spots.back().place.y});
            spots.push_back(last);
        }
        const float total = spots.back().along;
        if (spots.size() < 2 || (line.closed && total < kShortest)) {
            continue;
        }
        const auto fold = static_cast<std::size_t>(
            chance(origin.x + spots.front().place.x, origin.y + spots.front().place.y) *
            static_cast<float>(kFolds.size()));
        const float from = kFolds[std::min(fold, kFolds.size() - 1)];
        float to = nearest_fold(from + total / kTurfPeriod);
        if (to <= from) {
            to = from + total / kTurfPeriod;
        }
        const std::size_t first = result.mesh.positions.size();
        for (const Spot& spot : spots) {
            // Там, где траву засыпали, дёрн прячется под землю.
            const float full = 1 - std::clamp(spot.bare * 2 - 0.4F, 0.0F, 1.0F);
            const std::array<Rib, 7> ribs{{{-0.34F, 0.004F, 0.0F},
                                           {-0.10F, 0.022F * full, 0.10F},
                                           {0.02F * full, 0.012F * full, 0.18F},
                                           {0.075F * full, -0.045F * full, 0.27F},
                                           {0.10F * full, -0.14F * full, 0.45F},
                                           {0.095F * full, -0.27F * full, 0.72F},
                                           {0.075F * full, -0.40F * full, 1.0F}}};
            place_ribs(ribs, spot.place, spot.outward, spot.height, spot.rise,
                       from + (to - from) * spot.along / total, result);
        }
        add_quads(first, spots.size(), 7, false, result.mesh);
    }
}

void RimBuilder::build_foot(const RimMap& map, Vec2f origin, Ribbon& result) {
    result.clear();
    trace(map);
    for (Line& line : lines_) {
        smooth(line);
        measure(map, line);
        std::vector<Spot>& spots = line.spots;
        if (line.closed) {
            Spot last = spots.front();
            last.along = spots.back().along + length({last.place.x - spots.back().place.x,
                                                      last.place.y - spots.back().place.y});
            spots.push_back(last);
        }
        const float total = spots.back().along;
        if (spots.size() < 2 || (line.closed && total < kShortest)) {
            continue;
        }
        const float bumps = std::max(1.0F, std::round(total / 0.62F));
        const std::size_t first = result.mesh.positions.size();
        for (const Spot& spot : spots) {
            const float at = spot.along / total * bumps;
            const float bump = std::min(std::floor(at), bumps - 1);
            const float luck = chance(origin.x + spots.front().place.x + bump * 1.7F,
                                      origin.y + spots.front().place.y - bump * 2.3F);
            const float round = std::sqrt(std::max(0.0F, 1 - std::pow(2 * (at - bump) - 1, 2.0F)));
            const float lobe = round * (0.45F + 0.55F * luck);
            const std::array<Rib, 6> ribs{{{-0.16F, 0.11F, 0.0F},
                                           {-0.03F + 0.05F * lobe, 0.10F, 0.3F},
                                           {0.05F + 0.11F * lobe, 0.065F, 0.55F},
                                           {0.07F + 0.13F * lobe, 0.025F, 0.75F},
                                           {0.045F + 0.12F * lobe, 0.0F, 0.9F},
                                           {-0.02F + 0.10F * lobe, -0.02F, 1.0F}}};
            place_ribs(ribs, spot.place, spot.outward, spot.height, spot.rise, at, result);
        }
        add_quads(first, spots.size(), 6, false, result.mesh);
    }
}

} // namespace builto::meshing
