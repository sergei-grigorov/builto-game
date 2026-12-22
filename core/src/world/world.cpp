#include "builto/world/world.hpp"

#include <algorithm>
#include <array>
#include <unordered_set>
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

// Размеры ударов, 256 единиц на метр.
constexpr Coord kPocketRadius = 128;
constexpr Coord kPitRadius = 205;
constexpr Coord kPitLayer = kVoxelSize; ///< Толщина слоя, который снимает удар вниз.
constexpr Coord kPitHeadroom = 154;
constexpr Coord kPassageRadius = 205;
constexpr Coord kPassageCentre = 269; ///< Середина свода над полом.
constexpr Coord kPassageAdvance =
    82; ///< На сколько проход продвигается за удар, со сглаживанием меньше.

} // namespace

/// Полость, которую оставляет удар: снаружи число положительное, внутри отрицательное.
class World::Cavity {
public:
    explicit Cavity(const commands::Dig& dig) noexcept : cut_(dig.cut), centre_(dig.target) {
        // Пол держим на сетке: соседние удары дают один уровень, а не ступеньки.
        constexpr Coord kLevel = kVoxelSize;
        if (cut_ == commands::Cut::Pit) {
            floor_ = floor_div(dig.target.y + kLevel / 2, kLevel) * kLevel;
            top_ = dig.target.y + kPitHeadroom;
        } else if (cut_ == commands::Cut::Passage) {
            floor_ = floor_div(dig.feet.y + kLevel / 2, kLevel) * kLevel;
            constexpr Coord kBack = kPassageRadius - kPassageAdvance;
            centre_.x -= floor_div(dig.heading_x * kBack, 1024);
            centre_.z -= floor_div(dig.heading_z * kBack, 1024);
            centre_.y = floor_ + kPassageCentre;
        }
    }

    /// Опустить дно на слой.
    void deepen() noexcept { floor_ -= kPitLayer; }

    [[nodiscard]] NodeBox box() const noexcept {
        NodeBox box = box_around(centre_, metres(1) + kVoxelSize);
        if (cut_ == commands::Cut::Pit) {
            box.include(terrain::nearest_node({centre_.x, floor_ - 3 * kVoxelSize, centre_.z}));
        }
        return box;
    }

    [[nodiscard]] std::int64_t distance(Node node) const noexcept {
        const std::int64_t above_floor = to_density(floor_ - node.y * kVoxelSize);
        switch (cut_) {
        case commands::Cut::Pit: {
            const Node level{node.x, 0, node.z};
            const std::int64_t aside =
                separation(level, {centre_.x, 0, centre_.z}) - to_density(kPitRadius);
            const std::int64_t above = to_density(node.y * kVoxelSize - top_);
            return std::max({aside, above_floor, above});
        }
        case commands::Cut::Passage: {
            // Снизу стены отвесные, сверху купол, вытянутый вверх: сжимаем высоту и меряем шаром.
            const Coord rise = std::max<Coord>(node.y * kVoxelSize - centre_.y, 0);
            const Point flattened{centre_.x, node.y * kVoxelSize - rise * 4 / 5, centre_.z};
            const std::int64_t round = separation(node, flattened) - to_density(kPassageRadius);
            return std::max(round, above_floor);
        }
        case commands::Cut::Pocket:
            break;
        }
        return separation(node, centre_) - to_density(kPocketRadius);
    }

private:
    commands::Cut cut_;
    Point centre_;
    Coord floor_ = 0;
    Coord top_ = 0;
};

World::World(std::uint64_t seed)
    : store_(worldgen::HillsGenerator(seed)), field_(store_), soil_(store_) {}

commands::Outcome World::apply(const commands::Command& command) {
    const commands::Outcome outcome =
        std::visit([this](const auto& concrete) { return run(concrete); }, command);
    store_.refresh();
    return outcome;
}

void World::tick() {
    land_clods();
    if (!soil_.resting()) {
        soil_.tick();
    }
    store_.refresh();
}

std::int64_t World::airborne() const {
    std::int64_t sum = 0;
    for (const Clod& clod : clods_) {
        sum += clod.amount;
    }
    return sum;
}

void World::throw_soil(Point from, Node to, std::int64_t amount) {
    // Земля летит несколькими комками и ложится вразброс: куча растёт, а не возникает.
    constexpr std::array<Node, 5> kScatter{
        {{0, 0, 0}, {1, 0, 1}, {-1, 0, 0}, {0, 0, -1}, {1, 0, 0}}};
    constexpr std::int64_t kClodFill = 5 * kFullCell; // Около 0,08 кубометра.
    constexpr int kFlightTicks = 15;
    constexpr int kSpacing = 2;
    const std::int64_t count =
        std::clamp<std::int64_t>((amount + kClodFill - 1) / kClodFill, 1, kScatter.size());
    for (std::int64_t i = 0; i < count; ++i) {
        const std::int64_t portion = amount * (i + 1) / count - amount * i / count;
        if (portion <= 0) {
            continue;
        }
        Node place = to + kScatter[static_cast<std::size_t>(i)];
        if (solid(place)) {
            place = to;
        }
        place = surface_below(place);
        const int ticks = kFlightTicks + static_cast<int>(i) * kSpacing;
        clods_.push_back({place, portion, ticks});
        throws_.push_back({from,
                           {place.x * kVoxelSize, place.y * kVoxelSize, place.z * kVoxelSize},
                           portion,
                           ticks});
    }
}

Node World::surface_below(Node node) const {
    for (int i = 0; i < 64 && node.y > 0 && store_.occupied({node.x, node.y - 1, node.z}) == 0;
         ++i) {
        --node.y;
    }
    return node;
}

void World::land_clods() {
    for (Clod& clod : clods_) {
        if (--clod.ticks <= 0) {
            // Пока комок летел, место могли и выкопать, и засыпать.
            clod.amount = soil_.pour(surface_below(clod.place), clod.amount);
            ++clod.place.y;
        }
    }
    std::erase_if(clods_, [](const Clod& clod) { return clod.amount <= 0; });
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
    Cavity cavity(dig);
    const NodeBox box = cavity.box();
    // Сначала удар ровняет дно ямы и только по ровному идёт на слой глубже.
    const bool level = dig.cut == commands::Cut::Pit && uneven(cavity, box, dig.target);
    if (dig.cut == commands::Cut::Pit && !level) {
        cavity.deepen();
    }
    const std::int64_t clearance = floor_div(dig.target.y, kVoxelSize) + 3;
    for_each_node(box, [&](Node node) {
        if (node.y <= 0) {
            return; // Дно мира не копается.
        }
        if (level && solid({node.x, clearance, node.z})) {
            return; // Это стенка ямы, а не бугор на дне.
        }
        const Density before = store_.dense(node);
        const std::int64_t carved = cavity.distance(node);
        if (carved < before) {
            const auto after =
                static_cast<Density>(std::max<std::int64_t>(carved, -to_density(metres(2))));
            outcome.moved += terrain::fill_of(before) - terrain::fill_of(after);
            store_.set_dense(node, after);
        }
    });
    if (outcome.moved <= 0) {
        return outcome;
    }
    store_.refresh();
    outcome.moved += crumble(box);
    outcome.moved += drop_islands(box);
    soil_.wake(box);
    throw_soil(dig.target, choose_drop(dig), outcome.moved);
    return outcome;
}

bool World::uneven(const Cavity& cavity, const NodeBox& box, Point target) const {
    constexpr Fill kBump = 3 * kFullCell;
    const std::int64_t clearance = floor_div(target.y, kVoxelSize) + 3;
    Fill extra = 0;
    for_each_node(box, [&](Node node) {
        if (node.y > 0 && node.y < clearance && !solid({node.x, clearance, node.z})) {
            const std::int64_t carved = cavity.distance(node);
            const Density before = store_.dense(node);
            if (carved < before) {
                extra += terrain::fill_of(before) -
                         terrain::fill_of(static_cast<Density>(
                             std::max<std::int64_t>(carved, -to_density(metres(2)))));
            }
        }
    });
    return extra >= kBump;
}

std::int64_t World::crumble(const NodeBox& box) {
    // Тонкие гребни и клинья между ударами не держатся: после сглаживания на их месте воздух.
    constexpr Density kAir = -terrain::kDensityPerVoxel / 4;
    std::vector<Node> weak;
    for_each_node({box.min + Node{-1, -1, -1}, box.max + Node{1, 1, 1}}, [&](Node node) {
        if (node.y > 0 && store_.field(node) < kAir && terrain::fill_of(store_.dense(node)) > 0) {
            weak.push_back(node);
        }
    });
    std::int64_t fallen = 0;
    for (const Node& node : weak) {
        fallen += terrain::fill_of(store_.dense(node));
        store_.set_dense(node, -terrain::kDensityPerVoxel / 2);
    }
    return fallen;
}

std::int64_t World::drop_islands(const NodeBox& box) {
    // Кусок, который со всех сторон откопали, не висит в воздухе. От удара идём по земле, первым
    // делом вниз: ушли глубоко или набрали много - кусок держится, упёрлись раньше - это островок.
    constexpr std::size_t kLargest = 1500; // Около 23 кубометров.
    constexpr std::int64_t kDeepEnough = 12;
    // Последний шаг пробуется первым.
    constexpr std::array<Node, 6> kNeighbours{
        {{0, 1, 0}, {1, 0, 0}, {-1, 0, 0}, {0, 0, 1}, {0, 0, -1}, {0, -1, 0}}};
    const auto firm = [this](Node node) {
        return terrain::fill_of(store_.dense(node)) >= kFullCell / 2;
    };
    std::unordered_set<Node> held;
    std::int64_t fallen = 0;
    for_each_node(box, [&](Node seed) {
        if (!firm(seed) || held.contains(seed)) {
            return;
        }
        std::vector<Node> piece;
        std::vector<Node> ahead{seed};
        std::unordered_set<Node> seen{seed};
        bool anchored = false;
        while (!ahead.empty() && !anchored) {
            const Node node = ahead.back();
            ahead.pop_back();
            piece.push_back(node);
            anchored = node.y <= std::max<std::int64_t>(box.min.y - kDeepEnough, 0) ||
                       piece.size() >= kLargest;
            for (const Node& step : kNeighbours) {
                const Node next = node + step;
                if (held.contains(next)) {
                    anchored = true;
                } else if (!seen.contains(next) && firm(next)) {
                    seen.insert(next);
                    ahead.push_back(next);
                }
            }
        }
        if (anchored) {
            held.insert(seen.begin(), seen.end());
            return;
        }
        for (const Node& node : piece) {
            fallen += terrain::fill_of(store_.dense(node));
            store_.set_dense(node, -terrain::kDensityPerVoxel / 2);
        }
    });
    return fallen;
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
    constexpr std::int64_t kNearest = 9;   // 2,25 метра от удара
    constexpr std::int64_t kFarthest = 16; // 4 метра
    const Node hole = terrain::nearest_node(dig.target);
    const Node feet = terrain::nearest_node(dig.feet);

    std::int64_t best_score = 0;
    Node best{};
    bool found = false;
    // Начинаем с разных сторон, чтобы вал рос вокруг ямы, а не в одном месте.
    const auto turn = static_cast<std::size_t>(floor_div(dig.target.x + dig.target.z, 32) & 7);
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
            if (aside_x * aside_x + aside_z * aside_z < 36) {
                continue; // Под ноги себе не сыплем: полтора метра вокруг остаются чистыми.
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
            const bool rim = firm >= hole.y - 1; // На край, а не вглубь.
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
    const Node place = terrain::nearest_node(pour.place);
    throw_soil(pour.from, place, pour.amount);
    outcome.moved = pour.amount;
    return outcome;
}

std::vector<Node> World::heap_at(Point feet) const {
    // Насыпь - вся рыхлая земля, которая касается той, что под ногами.
    constexpr std::size_t kLargest = 20'000; // Около 300 кубометров.
    constexpr Fill kUnderfoot = 48;
    std::vector<Node> heap;
    std::unordered_set<Node> seen;
    const Node middle = terrain::nearest_node(feet);
    for_each_node({middle + Node{-1, -2, -1}, middle + Node{1, 0, 1}}, [&](Node node) {
        if (store_.loose(node) >= kUnderfoot && seen.insert(node).second) {
            heap.push_back(node);
        }
    });
    for (std::size_t i = 0; i < heap.size() && heap.size() < kLargest; ++i) {
        for_each_node(NodeBox::around(heap[i], 1), [&](Node node) {
            if (store_.loose(node) > 0 && seen.insert(node).second) {
                heap.push_back(node);
            }
        });
    }
    return heap;
}

commands::Outcome World::run(const commands::Stomp& stomp) {
    constexpr int kStomps = 3;
    commands::Outcome outcome;
    const std::vector<Node> heap = heap_at(stomp.feet);
    if (heap.empty()) {
        stomps_ = 0;
        return outcome;
    }
    // Прошлый прыжок был на этой же насыпи - счёт идёт дальше, на другой - начинается заново.
    const bool same = std::any_of(heap.begin(), heap.end(), [this](const Node& node) {
        return node.x == stomped_.x && node.z == stomped_.z;
    });
    stomps_ = same ? stomps_ + 1 : 1;
    stomped_ = heap.front();
    outcome.stomps_left = std::max(kStomps - stomps_, 0);
    if (outcome.stomps_left > 0) {
        return outcome;
    }
    for (const Node& node : heap) {
        // Объём ячейки прежний, меняется только то, держит ли земля форму.
        outcome.moved += store_.loose(node);
        store_.set_dense(node, terrain::density_of(store_.occupied(node)));
        store_.set_loose(node, 0);
        store_.set_made(node);
    }
    stomps_ = 0;
    return outcome;
}

} // namespace builto::world
