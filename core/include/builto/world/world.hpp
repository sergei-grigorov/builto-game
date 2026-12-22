#pragma once

#include "builto/commands/command.hpp"
#include "builto/soil/loose_soil.hpp"
#include "builto/terrain/solid_field.hpp"
#include "builto/terrain/terrain_store.hpp"

#include <cstdint>
#include <utility>
#include <vector>

namespace builto::world {

/// Комок земли в полёте: мир уже считает его землёй, а показ рисует, как он летит.
struct Throw {
    terrain::Point from;
    terrain::Point to;
    std::int64_t amount = 0;
    int ticks = 0; ///< Через сколько тиков упадёт.
};

/// Мир целиком: земля, её движение и команды, которые её меняют.
class World {
public:
    /// Тиков движения земли в секунду.
    static constexpr int kTicksPerSecond = 30;

    explicit World(std::uint64_t seed);
    World(const World&) = delete;
    World& operator=(const World&) = delete;

    commands::Outcome apply(const commands::Command& command);
    void tick();

    [[nodiscard]] const terrain::TerrainStore& terrain() const noexcept { return store_; }
    [[nodiscard]] const terrain::StoreField& field() const noexcept { return field_; }
    [[nodiscard]] bool resting() const noexcept { return soil_.resting() && clods_.empty(); }

    /// Есть ли рыхлая земля у самой поверхности в этой точке.
    [[nodiscard]] bool loose_at(terrain::Point point) const;

    /// Сколько земли сейчас в воздухе.
    [[nodiscard]] std::int64_t airborne() const;

    [[nodiscard]] std::vector<terrain::NodeBox> take_changed() { return store_.take_changed(); }
    /// Комки, которые полетели с прошлого вызова.
    [[nodiscard]] std::vector<Throw> take_throws() { return std::exchange(throws_, {}); }

private:
    class Cavity;
    struct Clod {
        terrain::Node place;
        std::int64_t amount = 0;
        int ticks = 0;
    };

    commands::Outcome run(const commands::Dig& dig);
    commands::Outcome run(const commands::Collect& collect);
    commands::Outcome run(const commands::Pour& pour);
    commands::Outcome run(const commands::Stomp& stomp);

    /// Есть ли на дне ямы под ударом бугры, которые стоит сначала срезать.
    [[nodiscard]] bool uneven(const Cavity& cavity, const terrain::NodeBox& box,
                              terrain::Point target) const;
    /// Осыпать то, что после удара осталось слишком тонким. Возвращает объём.
    std::int64_t crumble(const terrain::NodeBox& box);
    /// Обрушить куски, которые больше ни на чём не держатся. Возвращает объём.
    std::int64_t drop_islands(const terrain::NodeBox& box);
    void throw_soil(terrain::Point from, terrain::Node to, std::int64_t amount);
    void land_clods();
    [[nodiscard]] std::vector<terrain::Node> heap_at(terrain::Point feet) const;
    [[nodiscard]] terrain::Node surface_below(terrain::Node node) const;
    [[nodiscard]] terrain::Node choose_drop(const commands::Dig& dig) const;
    [[nodiscard]] bool solid(terrain::Node node) const;

    terrain::TerrainStore store_;
    terrain::StoreField field_;
    soil::LooseSoil soil_;
    std::vector<Clod> clods_;
    terrain::Node stomped_; ///< Где прыгали в прошлый раз.
    int stomps_ = 0;
    std::vector<Throw> throws_;
};

} // namespace builto::world
