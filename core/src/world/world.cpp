#include "builto/world/world.hpp"

#include <algorithm>
#include <array>
#include <cstdlib>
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
constexpr Coord kPitRadius = 205;
constexpr Coord kPitLayer = kVoxelSize; ///< Толщина слоя, который снимает удар вниз.
constexpr Coord kPitHeadroom = 154;
constexpr Coord kPassageRadius = 226;
constexpr Coord kPassageCentre = 226;  ///< Середина свода над полом.
constexpr Coord kPassageAdvance = 90;  ///< На сколько проход продвигается за удар.
constexpr Coord kPassageLift = 330;    ///< Выше этого над полом удар поднимает свод.
constexpr Coord kShaveDepth = 90;      ///< На сколько удар сверху отодвигает стенку.
constexpr Coord kOpenSky = metres(1000);

/// Земля падает с таким ускорением, 256 единиц на метр. Быстрее настоящего: так живее.
constexpr std::int64_t kFallGravity = 14 * kUnitsPerMetre;

} // namespace

Coord World::Ramp::height_at(Coord x, Coord z) const noexcept {
    const Coord along = floor_div((x - origin.x) * heading_x + (z - origin.z) * heading_z, 1024);
    return origin.y + floor_div(along * slope, 1024);
}

/// Полость, которую оставляет удар: снаружи число положительное, внутри отрицательное.
class World::Cavity {
public:
    Cavity(const commands::Dig& dig, const Ramp& ramp) noexcept
        : cut_(dig.cut), centre_(dig.target), ramp_(ramp),
          tilt_(1024 * 1024 /
                integer_root(1024 * 1024 + std::int64_t{ramp.slope} * ramp.slope)) {
        const auto step_back = [&](Coord distance) {
            centre_.x -= floor_div(dig.heading_x * distance, 1024);
            centre_.z -= floor_div(dig.heading_z * distance, 1024);
        };
        switch (cut_) {
        case commands::Cut::Pit:
            floor_ = level(dig.target.y);
            top_ = dig.target.y + kPitHeadroom;
            break;
        case commands::Cut::Shave:
            step_back(kPitRadius - kShaveDepth);
            floor_ = level(dig.target.y);
            top_ = kOpenSky;
            break;
        case commands::Cut::Passage:
            step_back(kPassageRadius - kPassageAdvance);
            centre_.y = ramp_.height_at(centre_.x, centre_.z) + kPassageCentre;
            lift_ = std::clamp<Coord>(
                dig.target.y - ramp_.height_at(dig.target.x, dig.target.z) - kPassageLift, 0,
                metres(4));
            break;
        }
    }

    /// Уровень пола держим на сетке: соседние удары дают один пол, а не ступеньки.
    [[nodiscard]] static constexpr Coord level(Coord height) noexcept {
        return floor_div(height + kVoxelSize / 2, kVoxelSize) * kVoxelSize;
    }

    /// Опустить дно на слой.
    void deepen() noexcept { floor_ -= kPitLayer; }

    [[nodiscard]] NodeBox box(const terrain::TerrainStore& store) const {
        NodeBox box = box_around(centre_, metres(1) + kVoxelSize);
        const Node middle = terrain::nearest_node(centre_);
        if (cut_ == commands::Cut::Passage) {
            box.include({middle.x, middle.y + lift_ / kVoxelSize + 5, middle.z});
        } else {
            box.include({middle.x, floor_div(floor_, kVoxelSize) - 3, middle.z});
        }
        if (cut_ == commands::Cut::Shave) {
            const std::int64_t surface = store.natural_height(middle.x, middle.z) /
                                         (kFinePerMetre / kUnitsPerMetre * kVoxelSize);
            box.include({middle.x, surface + 4, middle.z});
        }
        return box;
    }

    [[nodiscard]] std::int64_t distance(Node node) const noexcept {
        const Coord x = node.x * kVoxelSize;
        const Coord y = node.y * kVoxelSize;
        const Coord z = node.z * kVoxelSize;
        if (cut_ != commands::Cut::Passage) {
            const std::int64_t aside = separation({node.x, 0, node.z}, {centre_.x, 0, centre_.z}) -
                                       to_density(kPitRadius);
            return std::max({aside, to_density(floor_ - y), to_density(y - top_)});
        }
        // Сверху круглый свод, ниже середины стены почти отвесные. Наклонный проход - та же труба,
        // сдвинутая по высоте вдоль пути.
        const Coord floor = ramp_.height_at(x, z);
        const Coord rise = y - floor - kPassageCentre;
        const Coord round = rise > 0 ? std::max<Coord>(rise - lift_, 0) : rise / 3;
        const Point flat{centre_.x, y - round, centre_.z};
        return std::max(separation(node, flat) - to_density(kPassageRadius),
                        to_density(floor - y) * tilt_ / 1024);
    }

private:
    commands::Cut cut_;
    Point centre_;
    Ramp ramp_;
    std::int64_t tilt_; ///< Во сколько раз расстояние до наклонного пола меньше разницы высот.
    Coord floor_ = 0;
    Coord top_ = 0;
    Coord lift_ = 0;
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
        throw_spills();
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
        place = soil_.rest_below(place);
        const int ticks = kFlightTicks + static_cast<int>(i) * kSpacing;
        launch(from, place, portion, ticks);
    }
}

void World::throw_spills() {
    // Всё, что сорвалось рядом, летит вниз одним комом.
    struct Lump {
        Node from;
        Node over;
        std::int64_t amount = 0;
    };
    std::vector<Lump> lumps;
    for (const soil::Spill& spill : soil_.take_spills()) {
        const auto near = [&](const Lump& lump) {
            return std::abs(lump.over.x - spill.over.x) <= 1 &&
                   std::abs(lump.over.z - spill.over.z) <= 1 &&
                   std::abs(lump.over.y - spill.over.y) <= 2;
        };
        const auto lump = std::find_if(lumps.begin(), lumps.end(), near);
        if (lump != lumps.end()) {
            lump->amount += spill.amount;
        } else {
            lumps.push_back({spill.from, spill.over, spill.amount});
        }
    }
    for (const Lump& lump : lumps) {
        const Node place = soil_.rest_below(lump.over);
        const Coord fall = std::max<Coord>(lump.from.y - place.y, 1) * kVoxelSize;
        const std::int64_t ticks =
            integer_root(2 * fall * kTicksPerSecond * kTicksPerSecond / kFallGravity);
        launch(terrain::Point{lump.from.x * kVoxelSize, lump.from.y * kVoxelSize,
                              lump.from.z * kVoxelSize},
               place, lump.amount, std::max(static_cast<int>(ticks), 6));
    }
}

void World::launch(Point from, Node place, std::int64_t amount, int ticks) {
    clods_.push_back({place, amount, ticks});
    throws_.push_back({from,
                       {place.x * kVoxelSize, place.y * kVoxelSize, place.z * kVoxelSize},
                       amount,
                       ticks});
}

void World::land_clods() {
    for (Clod& clod : clods_) {
        if (--clod.ticks <= 0) {
            // Пока комок летел, место могли и выкопать, и засыпать.
            clod.amount = soil_.pour(soil_.rest_below(clod.place), clod.amount);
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
    if (dig.cut == commands::Cut::Passage) {
        follow_ramp(dig);
    }
    Cavity cavity(dig, ramp_);
    NodeBox box = cavity.box(store_);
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
    outcome.moved += drop_thin_roofs(dig, box);
    outcome.moved += drop_islands(box);
    soil_.wake(box);
    throw_soil(dig.target, choose_drop(dig), outcome.moved);
    dump_.amount += dump_.amount > 0 || dump_.place != Node{} ? outcome.moved : 0;
    return outcome;
}

void World::follow_ramp(const commands::Dig& dig) {
    // Ноги стоят на полу с точностью до пальца, поэтому пока ведут тот же ход, пол продолжает
    // прежнюю плоскость, а не начинается заново от каждой ступни.
    const std::int64_t together = std::int64_t{ramp_.heading_x} * dig.heading_x +
                                  std::int64_t{ramp_.heading_z} * dig.heading_z;
    const Coord gap = std::abs(ramp_.height_at(dig.feet.x, dig.feet.z) - dig.feet.y);
    const bool same = dig.slope != 0 && ramp_.slope == dig.slope &&
                      together > 1024 * 1024 * 7 / 8 && gap < kVoxelSize * 3 / 4;
    if (!same) {
        ramp_ = {dig.feet, dig.heading_x, dig.heading_z, dig.slope};
        if (dig.slope == 0) {
            ramp_.origin.y = Cavity::level(dig.feet.y);
        }
    }
}

std::int64_t World::drop_thin_roofs(const commands::Dig& dig, NodeBox& box) {
    constexpr std::int64_t kThin = 3; ///< Свод тоньше 75 сантиметров не держится.
    /// Если середина свода открылась, края над стенами рушатся и при большей толщине.
    constexpr std::int64_t kThinAside = 8;
    constexpr int kAside = 5;
    const auto firm = [this](Node node) {
        return terrain::fill_of(store_.dense(node)) >= kFullCell / 2;
    };
    std::int64_t fallen = 0;
    // Обрушить своды одного столбца. Вернёт, открылось ли небо.
    const auto drop = [&](std::int64_t x, std::int64_t z, std::int64_t thin) {
        const std::int64_t surface = store_.natural_height(x, z) /
                                     (kFinePerMetre / kUnitsPerMetre * kVoxelSize);
        const std::int64_t top = std::max(surface + 12, box.max.y);
        bool opened = false;
        bool air = false; // Пустота под сводом уже встретилась.
        for (std::int64_t y = std::max<std::int64_t>(box.min.y, 1); y <= top; ++y) {
            if (!firm({x, y, z})) {
                air = true;
                continue;
            }
            const std::int64_t bottom = y;
            while (y <= top && firm({x, y, z})) {
                ++y;
            }
            if (!air || y - bottom >= thin) {
                opened = false;
                continue;
            }
            for (std::int64_t up = bottom - 1; up <= y; ++up) {
                fallen += terrain::fill_of(store_.dense({x, up, z}));
                store_.set_dense({x, up, z}, -terrain::kDensityPerVoxel);
            }
            box.include({x, y + 1, z});
            opened = true;
        }
        return opened;
    };
    const bool along_x = std::abs(dig.heading_x) > std::abs(dig.heading_z);
    const NodeBox area = box;
    for (std::int64_t x = area.min.x; x <= area.max.x; ++x) {
        for (std::int64_t z = area.min.z; z <= area.max.z; ++z) {
            if (!drop(x, z, kThin) || dig.cut != commands::Cut::Passage) {
                continue;
            }
            for (const int side : {-1, 1}) {
                for (int step = 1; step <= kAside; ++step) {
                    const std::int64_t far = std::int64_t{side} * step;
                    if (!drop(along_x ? x : x + far, along_x ? z + far : z, kThinAside)) {
                        break;
                    }
                }
            }
        }
    }
    return fallen;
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

bool World::heap_fits(Node heap, std::int64_t foot, Node hole, Node feet) const {
    constexpr std::int64_t kChest = 6; // Полтора метра над ступнями: выше не забросить.
    constexpr std::int64_t kFoot = 6;  // Подножие кучи: полтора метра вокруг середины.
    const auto far = [](Node a, Node b) {
        return (a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z);
    };
    if (far(heap, hole) < 11 * 11 || far(heap, hole) > 20 * 20 || far(heap, feet) < 9 * 9 ||
        heap.y > feet.y + kChest || heap.y < feet.y - 6) {
        return false;
    }
    for (std::int64_t step = 1; step <= 4; ++step) { // На пути броска нет стены.
        if (solid({hole.x + (heap.x - hole.x) * step / 4, feet.y + kChest + 2,
                   hole.z + (heap.z - hole.z) * step / 4})) {
            return false;
        }
    }
    // Под подножием целая земля, а не край ямы.
    for (std::int64_t x = -kFoot; x <= kFoot; x += 3) {
        for (std::int64_t z = -kFoot; z <= kFoot; z += 3) {
            const Node under{heap.x + x, foot - 4, heap.z + z};
            if (x * x + z * z <= kFoot * kFoot + 9 && !solid(under)) {
                return false;
            }
        }
    }
    return true;
}

Node World::choose_drop(const commands::Dig& dig) {
    // Земля летит в одну кучу рядом с ямой, пока та не вырастет, потом начинается следующая.
    constexpr std::array<std::array<int, 2>, 12> kDirections{{{10, 0},
                                                              {9, 5},
                                                              {5, 9},
                                                              {0, 10},
                                                              {-5, 9},
                                                              {-9, 5},
                                                              {-10, 0},
                                                              {-9, -5},
                                                              {-5, -9},
                                                              {0, -10},
                                                              {5, -9},
                                                              {9, -5}}};
    constexpr std::int64_t kHeap = 5 * terrain::kFillPerCubicMetre;
    const Node hole = terrain::nearest_node(dig.target);
    const Node feet = terrain::nearest_node(dig.feet);
    const auto top_of = [&](std::int64_t x, std::int64_t z) {
        std::int64_t top = feet.y + 10;
        while (top > feet.y - 12 && !solid({x, top, z})) {
            --top;
        }
        return Node{x, top, z};
    };
    if (dump_.amount > 0 && dump_.amount < kHeap) {
        const Node top = top_of(dump_.place.x, dump_.place.z);
        if (heap_fits(top, dump_.place.y, hole, feet)) {
            return {top.x, top.y + 2, top.z};
        }
    }
    // Начинаем с разных сторон, чтобы кучи встали вокруг ямы.
    const auto turn = static_cast<std::size_t>(floor_div(dig.target.x + dig.target.z, 64) & 15);
    for (const std::int64_t reach : {14, 17, 12, 19}) {
        for (std::size_t i = 0; i < kDirections.size(); ++i) {
            const auto& [dx, dz] = kDirections[(turn + i * 5) % kDirections.size()];
            const Node top =
                top_of(hole.x + floor_div(dx * reach, 10), hole.z + floor_div(dz * reach, 10));
            if (store_.loose(top) == 0 && heap_fits(top, top.y, hole, feet)) {
                dump_ = {top, 0};
                return {top.x, top.y + 2, top.z};
            }
        }
    }
    dump_ = {};
    // Глубоко в земле бросать некуда: сыплется вниз между местом удара и копающим.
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
        outcome.moved += sweep(box);
        soil_.wake(box);
    }
    return outcome;
}

std::int64_t World::sweep(const NodeBox& box) {
    // Тонкий слой, который остался от кучи, забираем до крошки: под ним чистая трава.
    constexpr Fill kFilm = 48; // Меньше пяти сантиметров.
    std::int64_t swept = 0;
    for (std::int64_t x = box.min.x - 2; x <= box.max.x + 2; ++x) {
        for (std::int64_t z = box.min.z - 2; z <= box.max.z + 2; ++z) {
            Fill column = 0;
            for (std::int64_t y = box.min.y - 1; y <= box.max.y + 1; ++y) {
                column += store_.loose({x, y, z});
            }
            if (column == 0 || column > kFilm) {
                continue;
            }
            for (std::int64_t y = box.min.y - 1; y <= box.max.y + 1; ++y) {
                if (store_.loose({x, y, z}) > 0) {
                    store_.set_loose({x, y, z}, 0);
                }
            }
            swept += column;
        }
    }
    return swept;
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
