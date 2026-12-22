#pragma once

#include "builto/commands/command.hpp"
#include "builto/soil/loose_soil.hpp"
#include "builto/terrain/solid_field.hpp"
#include "builto/terrain/terrain_store.hpp"

#include <cstdint>

namespace builto::world {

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
    [[nodiscard]] bool resting() const noexcept { return soil_.resting(); }

    /// Есть ли рыхлая земля у самой поверхности в этой точке.
    [[nodiscard]] bool loose_at(terrain::Point point) const;

    [[nodiscard]] std::vector<terrain::NodeBox> take_changed() { return store_.take_changed(); }

private:
    commands::Outcome run(const commands::Dig& dig);
    commands::Outcome run(const commands::Collect& collect);
    commands::Outcome run(const commands::Pour& pour);
    commands::Outcome run(const commands::Tamp& tamp);

    [[nodiscard]] terrain::Node choose_drop(const commands::Dig& dig) const;
    [[nodiscard]] bool solid(terrain::Node node) const;

    terrain::TerrainStore store_;
    terrain::StoreField field_;
    soil::LooseSoil soil_;
};

} // namespace builto::world
