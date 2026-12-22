#include "builto/world/world.hpp"

#include <algorithm>
#include <array>
#include <vector>

namespace builto::world {
namespace {

using terrain::Density;
using terrain::Fill;
using terrain::kFullCell;
using terrain::kVoxelSize;
using terrain::Node;
using terrain::NodeBox;
using terrain::Point;

/// Целый корень с округлением вниз.
std::int64_t integer_root(std::int64_t value) noexcept {
    std::int64_t root = 0;
    std::int64_t bit = std::int64_t{1} << 40;
    while (bit > value) {
        bit >>= 2;
    }
    for (; bit != 0; bit >>= 2) {
        if (value >= root + bit) {
            value -= root + bit;
            root = (root >> 1) + bit;
        } else {
            root >>= 1;
        }
    }
    return root;
}

/// Расстояние от узла до точки в единицах плотности.
std::int64_t separation(Node node, Point point) noexcept {
    const std::int64_t dx = node.x * kVoxelSize - point.x;
    const std::int64_t dy = node.y * kVoxelSize - point.y;
    const std::int64_t dz = node.z * kVoxelSize - point.z;
    constexpr std::int64_t kScale = terrain::kDensityPerMetre / kUnitsPerMetre;
    return integer_root((dx * dx + dy * dy + dz * dz) * kScale * kScale);
}

constexpr std::int64_t to_density(Coord length) noexcept {
    return length * (terrain::kDensityPerMetre / kUnitsPerMetre);
}

/// Узлы, до которых достаёт шар, и ещё один слой вокруг.
NodeBox box_around(Point centre, Coord radius) noexcept {
    return NodeBox::around(terrain::nearest_node(centre), radius / kVoxelSize + 2);
}

template <typename Visit>
void for_each_node(const NodeBox& box, Visit&& visit) {
    for (std::int64_t y = box.min.y; y <= box.max.y; ++y) {
        for (std::int64_t x = box.min.x; x <= box.max.x; ++x) {
            for (std::int64_t z = box.min.z; z <= box.max.z; ++z) {
                visit(Node{x, y, z});
            }
        }
    }
}

} // namespace

World::World(std::uint64_t seed)
    : store_(worldgen::HillsGenerator(seed)), field_(store_), soil_(store_) {}

commands::Outcome World::apply(const commands::Command& command) {
    const commands::Outcome outcome =
        std::visit([this](const auto& concrete) { return run(concrete); }, command);
    store_.refresh();
    return outcome;
}

void World::tick() {
    if (!soil_.resting()) {
        soil_.tick();
        store_.refresh();
    }
}

bool World::solid(Node node) const {
    return store_.occupied(node) >= kFullCell / 2;
}

bool World::loose_at(Point point) const {
    const Node middle = terrain::nearest_node(point);
    Fill loose = 0;
    for_each_node(NodeBox::around(middle, 1), [&](Node node) { loose += store_.loose(node); });
    return loose >= kFullCell / 2;
}

commands::Outcome World::run(const commands::Dig& dig) {
    commands::Outcome outcome;
    const NodeBox box = box_around(dig.centre, dig.radius);
    for_each_node(box, [&](Node node) {
        if (node.y <= 0) {
            return; // Дно мира не копается.
        }
        const Density before = store_.dense(node);
        const std::int64_t carved = separation(node, dig.centre) - to_density(dig.radius);
        if (carved < before) {
            const auto after =
                static_cast<Density>(std::max<std::int64_t>(carved, -to_density(metres(2))));
            outcome.moved += terrain::fill_of(before) - terrain::fill_of(after);
            store_.set_dense(node, after);
        }
    });
    if (outcome.moved > 0) {
        soil_.wake(box);
        outcome.leftover = soil_.pour(choose_drop(dig), outcome.moved);
    }
    return outcome;
}

Node World::choose_drop(const commands::Dig& dig) const {
    // Земля летит туда, где повыше и поближе: на край ямы, если он не выше груди. Если такого
    // места не видно, она просто сыплется вниз между ямой и копающим.
    constexpr std::array<std::array<int, 2>, 8> kDirections{{
        {10, 0},
        {7, 7},
        {0, 10},
        {-7, 7},
        {-10, 0},
        {-7, -7},
        {0, -10},
        {7, -7},
    }};
    constexpr std::int64_t kChest = 5;     // 1,25 метра над ступнями
    constexpr std::int64_t kNearest = 5;   // 1,25 метра от ямы
    constexpr std::int64_t kFarthest = 11; // 2,75 метра
    const Node hole = terrain::nearest_node(dig.centre);
    const Node feet = terrain::nearest_node(dig.feet);

    std::int64_t best_score = 0;
    Node best{};
    bool found = false;
    // Начинаем с разных сторон, чтобы вал рос вокруг ямы, а не в одном месте.
    const auto turn = static_cast<std::size_t>(floor_div(dig.centre.x + dig.centre.z, 32) & 7);
    for (std::size_t i = 0; i < kDirections.size(); ++i) {
        const auto& [dx, dz] = kDirections[(turn + i) % kDirections.size()];
        for (std::int64_t reach = kNearest; reach <= kFarthest; ++reach) {
            const Node column{hole.x + floor_div(dx * reach, 10), 0,
                              hole.z + floor_div(dz * reach, 10)};
            const std::int64_t aside_x = column.x - feet.x;
            const std::int64_t aside_z = column.z - feet.z;
            if (solid({column.x, feet.y + kChest + 2, column.z})) {
                break; // Стена: дальше в эту сторону не перебросить.
            }
            if (aside_x * aside_x + aside_z * aside_z < 10) {
                continue; // Себе на голову не сыплем.
            }
            std::int64_t top = feet.y + kChest + 1;
            while (top > feet.y - 8 && !solid({column.x, top, column.z})) {
                --top;
            }
            if (top > feet.y + kChest || top <= feet.y - 8) {
                continue;
            }
            // Считаем от плотной земли: иначе растущая куча притягивала бы новые порции и
            // сползала обратно в яму. Лишний метр полёта стоит дешевле, чем место пониже.
            std::int64_t firm = top;
            while (store_.loose({column.x, firm, column.z}) > 0) {
                --firm;
            }
            const std::int64_t score =
                (firm - feet.y) * 12 - (top - firm) * 10 - (reach - kNearest) * 4;
            const bool rim = firm > feet.y || hole.y < feet.y;
            if (rim && (!found || score > best_score)) {
                best = {column.x, top + 2, column.z};
                best_score = score;
                found = true;
            }
        }
    }
    if (found) {
        return best;
    }
    const std::int64_t step_x = std::clamp<std::int64_t>(feet.x - hole.x, -2, 2);
    const std::int64_t step_z = std::clamp<std::int64_t>(feet.z - hole.z, -2, 2);
    const Node between{hole.x + step_x, hole.y, hole.z + step_z};
    return solid(between) ? hole : between;
}

commands::Outcome World::run(const commands::Collect& collect) {
    commands::Outcome outcome;
    const NodeBox box = box_around(collect.centre, collect.radius);
    std::vector<Node> found;
    for_each_node(box, [&](Node node) {
        if (store_.loose(node) > 0 &&
            separation(node, collect.centre) <= to_density(collect.radius)) {
            found.push_back(node);
        }
    });
    // Сверху вниз: куча убывает, а не проседает изнутри.
    std::reverse(found.begin(), found.end());
    for (const Node& node : found) {
        const std::int64_t portion =
            std::min<std::int64_t>(store_.loose(node), collect.limit - outcome.moved);
        if (portion <= 0) {
            break;
        }
        store_.set_loose(node, store_.loose(node) - static_cast<Fill>(portion));
        outcome.moved += portion;
    }
    if (outcome.moved > 0) {
        soil_.wake(box);
    }
    return outcome;
}

commands::Outcome World::run(const commands::Pour& pour) {
    commands::Outcome outcome;
    outcome.leftover = soil_.pour(terrain::nearest_node(pour.place), pour.amount);
    outcome.moved = pour.amount - outcome.leftover;
    return outcome;
}

commands::Outcome World::run(const commands::Tamp& tamp) {
    commands::Outcome outcome;
    const NodeBox box = box_around(tamp.centre, tamp.radius);
    for_each_node(box, [&](Node node) {
        const Fill loose = store_.loose(node);
        if (loose <= 0 || separation(node, tamp.centre) > to_density(tamp.radius)) {
            return;
        }
        // Объём ячейки прежний, меняется только то, держит ли земля форму.
        store_.set_dense(node, terrain::density_of(store_.occupied(node)));
        store_.set_loose(node, 0);
        outcome.moved += loose;
    });
    return outcome;
}

} // namespace builto::world
