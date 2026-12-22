#include "builto/soil/loose_soil.hpp"

#include <algorithm>
#include <array>
#include <deque>
#include <tuple>
#include <unordered_set>
#include <utility>

namespace builto::soil {
namespace {

using terrain::Fill;
using terrain::kFullCell;
using terrain::Node;

/// Перепад между соседними столбцами, с которого земля начинает ссыпаться: 37 градусов.
constexpr Fill kRepose = kFullCell * 3 / 4;
/// То же для соседа по диагонали: до него в 1,41 раза дальше.
constexpr Fill kReposeDiagonal = kRepose * 141 / 100;
/// Меньшие порции не сдвигаются, иначе куча никогда не успокоится.
constexpr Fill kSmallestMove = 6;
/// Ячеек, которые обойдёт насыпание в поисках места.
constexpr std::size_t kPourLimit = 20'000;

struct Side {
    Node step;
    Fill repose;
};

constexpr std::array<Side, 8> kSides{{
    {{1, 0, 0}, kRepose},
    {{0, 0, 1}, kRepose},
    {{-1, 0, 0}, kRepose},
    {{0, 0, -1}, kRepose},
    {{1, 0, 1}, kReposeDiagonal},
    {{-1, 0, 1}, kReposeDiagonal},
    {{-1, 0, -1}, kReposeDiagonal},
    {{1, 0, -1}, kReposeDiagonal},
}};

constexpr Node kDown{0, -1, 0};

/// Снизу вверх: нижние ячейки освобождают место верхним в том же тике.
bool falls_first(const Node& a, const Node& b) noexcept {
    return std::tie(a.y, a.x, a.z) < std::tie(b.y, b.x, b.z);
}

} // namespace

Fill LooseSoil::room(Node node) const {
    return kFullCell - store_.occupied(node);
}

std::int64_t LooseSoil::pour(Node start, std::int64_t amount) {
    constexpr std::array<Node, 6> kSpread{{
        {0, -1, 0},
        {1, 0, 0},
        {0, 0, 1},
        {-1, 0, 0},
        {0, 0, -1},
        {0, 1, 0},
    }};
    std::deque<Node> queue{start};
    std::unordered_set<Node> seen{start};
    while (amount > 0 && !queue.empty() && seen.size() < kPourLimit) {
        const Node node = queue.front();
        queue.pop_front();
        const Fill portion = static_cast<Fill>(std::min<std::int64_t>(room(node), amount));
        if (portion <= 0 && node != start) {
            continue; // Упёрлись в землю: дальше в эту сторону насыпать некуда.
        }
        if (portion > 0) {
            store_.set_loose(node, store_.loose(node) + portion);
            amount -= portion;
            wake_around(node);
        }
        for (const Node& step : kSpread) {
            if (seen.insert(node + step).second) {
                queue.push_back(node + step);
            }
        }
    }
    return amount;
}

void LooseSoil::wake(const terrain::NodeBox& box) {
    for (std::int64_t x = box.min.x - 1; x <= box.max.x + 1; ++x) {
        for (std::int64_t y = box.min.y - 1; y <= box.max.y + 1; ++y) {
            for (std::int64_t z = box.min.z - 1; z <= box.max.z + 1; ++z) {
                if (store_.loose({x, y, z}) > 0) {
                    active_.push_back({x, y, z});
                }
            }
        }
    }
}

void LooseSoil::wake_around(Node node) {
    active_.push_back(node);
    for (std::int64_t up = 0; up <= 1; ++up) {
        const Node level{node.x, node.y + up, node.z};
        if (up == 1) {
            active_.push_back(level);
        }
        for (const Side& side : kSides) {
            active_.push_back(level + side.step);
        }
    }
}

void LooseSoil::move(Node from, Node to, Fill amount) {
    store_.set_loose(from, store_.loose(from) - amount);
    store_.set_loose(to, store_.loose(to) + amount);
    wake_around(from);
    wake_around(to);
}

void LooseSoil::tick() {
    ++tick_;
    std::vector<Node> current = std::exchange(active_, {});
    std::sort(current.begin(), current.end(), falls_first);
    current.erase(std::unique(current.begin(), current.end()), current.end());

    for (const Node& node : current) {
        Fill amount = store_.loose(node);
        if (amount <= 0) {
            continue;
        }
        const Fill below = std::min(amount, room(node + kDown));
        if (below > 0) {
            move(node, node + kDown, below);
            amount -= below;
        }
        if (amount < kSmallestMove) {
            continue;
        }
        // Первая сторона каждый раз другая, чтобы кучи не кренились в одну сторону.
        const std::size_t turn = static_cast<std::size_t>(tick_ + node.x * 3 + node.z * 5) % 8;
        for (std::size_t i = 0; i < kSides.size() && amount >= kSmallestMove; ++i) {
            const Side& side = kSides[(turn + i) % kSides.size()];
            const Node aside = node + side.step;
            const Fill space = room(aside);
            if (space < kSmallestMove) {
                continue;
            }
            const Fill drop = store_.occupied(node) - store_.occupied(aside) + room(aside + kDown);
            const Fill portion = std::min({(drop - side.repose) / 2, amount, space});
            if (portion >= kSmallestMove) {
                move(node, aside, portion);
                amount -= portion;
            }
        }
    }
}

} // namespace builto::soil
