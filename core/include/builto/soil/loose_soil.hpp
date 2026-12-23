#pragma once

#include "builto/terrain/terrain_store.hpp"

#include <cstdint>
#include <utility>
#include <vector>

namespace builto::soil {

/// Земля, которая сорвалась с края: она уже вынута и падает комком.
struct Spill {
    terrain::Node from; ///< Откуда сорвалась.
    terrain::Node over; ///< Над каким местом падает.
    std::int64_t amount = 0;
};

/// Рыхлая земля: ложится горкой, а с обрыва срывается комьями. Объём сохраняется до доли ячейки.
/// Считает в целых числах и в одном и том же порядке, поэтому кучи везде одинаковы.
class LooseSoil {
public:
    explicit LooseSoil(terrain::TerrainStore& store) : store_(store) {}

    /// Насыпать землю в свободные ячейки, начиная с узла. Вернёт то, что не поместилось.
    [[nodiscard]] std::int64_t pour(terrain::Node start, std::int64_t amount);

    /// Проверить, не лишилась ли опоры рыхлая земля в этом месте и вокруг.
    void wake(const terrain::NodeBox& box);

    /// Один тик: куча принимает устойчивую форму сразу, а не ползёт на глазах.
    void tick();

    /// Что сорвалось с краёв с прошлого вызова. Эту землю нужно вернуть через pour().
    [[nodiscard]] std::vector<Spill> take_spills() { return std::exchange(spills_, {}); }

    /// Нижнее свободное место под узлом.
    [[nodiscard]] terrain::Node rest_below(terrain::Node node) const;

    [[nodiscard]] bool resting() const noexcept { return active_.empty(); }

private:
    void relax();
    /// Под узлом пусто хотя бы на обрыв: земля тут падает, а не скользит.
    [[nodiscard]] bool over_edge(terrain::Node node) const;
    void spill(terrain::Node from, terrain::Node over, terrain::Fill amount);
    void wake_around(terrain::Node node);
    void move(terrain::Node from, terrain::Node to, terrain::Fill amount);
    [[nodiscard]] terrain::Fill room(terrain::Node node) const;

    terrain::TerrainStore& store_;
    std::vector<std::uint64_t> active_; ///< Ячейки, которым есть куда двигаться.
    std::vector<Spill> spills_;
    std::uint32_t pass_ = 0;
};

} // namespace builto::soil
