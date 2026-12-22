#pragma once

#include "builto/terrain/terrain_store.hpp"

#include <cstdint>
#include <vector>

namespace builto::soil {

/// Рыхлая земля: падает, ссыпается горкой и ложится. Объём сохраняется до доли ячейки.
/// Считает в целых числах и в одном и том же порядке, поэтому кучи везде одинаковы.
class LooseSoil {
public:
    explicit LooseSoil(terrain::TerrainStore& store) : store_(store) {}

    /// Насыпать землю в свободные ячейки, начиная с узла. Вернёт то, что не поместилось.
    [[nodiscard]] std::int64_t pour(terrain::Node start, std::int64_t amount);

    /// Проверить, не лишилась ли опоры рыхлая земля в этом месте и вокруг.
    void wake(const terrain::NodeBox& box);

    /// Один тик движения.
    void tick();

    [[nodiscard]] bool resting() const noexcept { return active_.empty(); }

private:
    void wake_around(terrain::Node node);
    void move(terrain::Node from, terrain::Node to, terrain::Fill amount);
    [[nodiscard]] terrain::Fill room(terrain::Node node) const;

    terrain::TerrainStore& store_;
    std::vector<std::uint64_t> active_; ///< Ячейки, которым есть куда двигаться.
    std::uint32_t tick_ = 0;
};

} // namespace builto::soil
