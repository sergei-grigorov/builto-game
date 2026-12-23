#include "builto/soil/loose_soil.hpp"

#include <algorithm>
#include <array>
#include <deque>
#include <unordered_set>
#include <utility>

namespace builto::soil {
namespace {

using terrain::Fill;
using terrain::kFullCell;
using terrain::Node;

/// Перепад между соседними столбцами, с которого земля начинает ссыпаться: 30 градусов.
constexpr Fill kRepose = kFullCell * 58 / 100;
/// То же для соседа по диагонали: до него в 1,41 раза дальше.
constexpr Fill kReposeDiagonal = kRepose * 141 / 100;
/// Меньшие порции не сдвигаются, иначе куча никогда не успокоится.
constexpr Fill kSmallestMove = 6;
/// Обрыв - пустота хотя бы на столько ячеек вниз: 75 сантиметров.
constexpr std::int64_t kEdge = 3;
/// Меньше этого с обрыва не срывается.
constexpr Fill kSmallestSpill = 24;
/// Куча оседает за один-два тика, но не дольше отведённой работы.
constexpr int kPassesPerTick = 24;
constexpr std::size_t kWorkPerTick = 3000;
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

// Ячейка одним числом: сначала высота, потом x и z. Так тысячи ячеек сортируются быстро, а нижние
// идут первыми и освобождают место верхним в том же тике.
constexpr int kSideBits = 24;
constexpr std::int64_t kSideOffset = std::int64_t{1} << (kSideBits - 1);
constexpr std::int64_t kSideMask = (std::int64_t{1} << kSideBits) - 1;

constexpr std::uint64_t encode(const Node& node) noexcept {
    return static_cast<std::uint64_t>(node.y + 256) << (2 * kSideBits) |
           static_cast<std::uint64_t>((node.x + kSideOffset) & kSideMask) << kSideBits |
           static_cast<std::uint64_t>((node.z + kSideOffset) & kSideMask);
}

constexpr Node decode(std::uint64_t code) noexcept {
    const auto part = [code](int shift) {
        return static_cast<std::int64_t>(code >> shift) & kSideMask;
    };
    return {part(kSideBits) - kSideOffset, static_cast<std::int64_t>(code >> (2 * kSideBits)) - 256,
            part(0) - kSideOffset};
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
                    active_.push_back(encode({x, y, z}));
                }
            }
        }
    }
}

void LooseSoil::wake_around(Node node) {
    active_.push_back(encode(node));
    for (std::int64_t up = 0; up <= 1; ++up) {
        const Node level{node.x, node.y + up, node.z};
        if (up == 1) {
            active_.push_back(encode(level));
        }
        for (const Side& side : kSides) {
            active_.push_back(encode(level + side.step));
        }
    }
}

void LooseSoil::move(Node from, Node to, Fill amount) {
    store_.set_loose(from, store_.loose(from) - amount);
    store_.set_loose(to, store_.loose(to) + amount);
    wake_around(from);
    wake_around(to);
}

bool LooseSoil::over_edge(Node node) const {
    for (std::int64_t down = 1; down <= kEdge; ++down) {
        if (node.y - down < 0 || store_.occupied({node.x, node.y - down, node.z}) > kFullCell / 4) {
            return false;
        }
    }
    return true;
}

void LooseSoil::spill(Node from, Node over, Fill amount) {
    store_.set_loose(from, store_.loose(from) - amount);
    spills_.push_back({from, over, amount});
    wake_around(from);
}

Node LooseSoil::rest_below(Node node) const {
    for (int i = 0; i < 256 && node.y > 0 && store_.occupied({node.x, node.y - 1, node.z}) == 0;
         ++i) {
        --node.y;
    }
    return node;
}

void LooseSoil::tick() {
    std::size_t work = 0;
    for (int pass = 0; pass < kPassesPerTick && work < kWorkPerTick && !resting(); ++pass) {
        work += active_.size();
        relax();
    }
}

void LooseSoil::relax() {
    ++pass_;
    std::vector<std::uint64_t> current = std::exchange(active_, {});
    std::sort(current.begin(), current.end());
    current.erase(std::unique(current.begin(), current.end()), current.end());

    for (const std::uint64_t code : current) {
        const Node node = decode(code);
        Fill amount = store_.loose(node);
        if (amount <= 0) {
            continue;
        }
        if (over_edge(node)) {
            spill(node, node + kDown, amount);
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
        const std::size_t turn = static_cast<std::size_t>(pass_ + node.x * 3 + node.z * 5) % 8;
        for (std::size_t i = 0; i < kSides.size() && amount >= kSmallestMove; ++i) {
            const Side& side = kSides[(turn + i) % kSides.size()];
            const Node aside = node + side.step;
            const Fill space = room(aside);
            if (space < kSmallestMove) {
                continue;
            }
            if (space > kFullCell / 2 && over_edge(aside)) {
                // У самого обрыва держится только тонкий слой, остальное срывается комом.
                if (amount >= kSmallestSpill) {
                    spill(node, aside, amount);
                    amount = 0;
                }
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
