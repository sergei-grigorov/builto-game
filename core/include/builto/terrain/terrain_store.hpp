#pragma once

#include "builto/terrain/soil.hpp"
#include "builto/worldgen/hills_generator.hpp"

#include <array>
#include <memory>
#include <unordered_map>
#include <utility>
#include <vector>

namespace builto::terrain {

/// Кусок изменённой земли 16 на 16 на 16 узлов.
struct Chunk {
    static constexpr int kBits = 4;
    static constexpr int kSize = 1 << kBits;
    static constexpr std::size_t kCount = std::size_t{1} << (3 * kBits);

    std::array<Density, kCount> dense{};       ///< Плотная земля.
    std::array<std::uint16_t, kCount> loose{}; ///< Рыхлая земля в долях ячейки.
    std::array<std::uint8_t, kCount> made{}; ///< 1, если плотную землю сюда принесли и утрамбовали.
    /// Насколько поверхность у узла покрыта рыхлой и утрамбованной землёй, 0-255. Для показа.
    std::array<std::uint8_t, kCount> loose_cover{};
    std::array<std::uint8_t, kCount> made_cover{};
    std::array<Density, kCount> field{}; ///< Общая поверхность: её видно и по ней ходят.

    /// Столбец по высоте лежит в памяти подряд.
    [[nodiscard]] static constexpr std::size_t index(Node node) noexcept {
        constexpr std::int64_t kMask = kSize - 1;
        return static_cast<std::size_t>(((node.x & kMask) << (2 * kBits)) |
                                        ((node.z & kMask) << kBits) | (node.y & kMask));
    }
    [[nodiscard]] static constexpr Node key_of(Node node) noexcept {
        return {node.x >> kBits, node.y >> kBits, node.z >> kBits};
    }
};

/// Изменённая земля одного участка на один момент. Фоновые потоки читают её без блокировок,
/// пока главный меняет мир дальше: куски после снимка не правятся, а копируются.
class TerrainSnapshot {
public:
    struct Piece {
        Node key;
        std::shared_ptr<const Chunk> chunk;
    };

    TerrainSnapshot(const worldgen::HillsGenerator& generator, std::vector<Piece> pieces)
        : generator_(generator), pieces_(std::move(pieces)) {}

    [[nodiscard]] const worldgen::HillsGenerator& generator() const noexcept { return generator_; }
    [[nodiscard]] const std::vector<Piece>& pieces() const noexcept { return pieces_; }

private:
    worldgen::HillsGenerator generator_;
    std::vector<Piece> pieces_;
};

/// Земля мира: нетронутая считается из генератора, изменённая хранится кусками.
class TerrainStore {
public:
    explicit TerrainStore(const worldgen::HillsGenerator& generator) : generator_(generator) {}

    [[nodiscard]] const worldgen::HillsGenerator& generator() const noexcept { return generator_; }

    [[nodiscard]] Density dense(Node node) const;
    [[nodiscard]] Fill loose(Node node) const;
    /// Утрамбована ли здесь насыпанная земля: травы на ней нет.
    [[nodiscard]] bool made(Node node) const;
    /// Общая поверхность. Верна после refresh().
    [[nodiscard]] Density field(Node node) const;
    /// Вся земля в ячейке, плотная и рыхлая.
    [[nodiscard]] Fill occupied(Node node) const { return fill_of(dense(node)) + loose(node); }

    void set_dense(Node node, Density value);
    void set_loose(Node node, Fill value);
    void set_made(Node node);

    /// Пересчитать поверхность там, где менялась земля.
    void refresh();

    /// Где изменилась поверхность с прошлого вызова.
    [[nodiscard]] std::vector<NodeBox> take_changed();

    /// Есть ли изменения рядом с этой ячейкой сетки.
    [[nodiscard]] bool edited(Node node) const { return find(Chunk::key_of(node)) != nullptr; }
    [[nodiscard]] std::size_t chunk_count() const noexcept { return chunks_.size(); }

    [[nodiscard]] TerrainSnapshot snapshot(const NodeBox& box) const;

    /// Высота нетронутой земли над узлом.
    [[nodiscard]] FineHeight natural_height(std::int64_t x, std::int64_t z) const;

private:
    using Heights = std::array<FineHeight, std::size_t{1} << (2 * Chunk::kBits)>;

    [[nodiscard]] const Chunk* find(Node key) const;
    [[nodiscard]] Chunk& edit(Node key);
    void touch(Node node);
    void recompute(Node key, const NodeBox& box);

    worldgen::HillsGenerator generator_;
    std::unordered_map<Node, std::shared_ptr<Chunk>> chunks_;
    std::unordered_map<Node, NodeBox> dirty_;
    std::vector<NodeBox> changed_;
    // Рабочая память recompute().
    std::vector<std::uint64_t> soft_;
    std::vector<std::uint64_t> blurred_;
    std::vector<std::uint8_t> changed_cells_;
    std::vector<std::uint8_t> reached_;
    mutable std::unordered_map<Node, std::unique_ptr<Heights>> heights_;
    mutable Node last_key_{};
    mutable const Chunk* last_chunk_ = nullptr;
};

/// Плотность нетронутой земли: дно мира и всё под ним - сплошная земля.
[[nodiscard]] constexpr Density natural_density(FineHeight height, std::int64_t y) noexcept {
    constexpr std::int64_t kFinePerVoxel = kVoxelSize << (kFineBits - kCoordBits);
    constexpr std::int64_t kFinePerDensity = kFinePerMetre / kDensityPerMetre;
    const std::int64_t value = floor_div(height - y * kFinePerVoxel, kFinePerDensity);
    return static_cast<Density>(std::clamp<std::int64_t>(value, INT16_MIN, INT16_MAX));
}

} // namespace builto::terrain
