#pragma once

#include "builto/terrain/tile.hpp"

#include <array>
#include <map>
#include <optional>
#include <vector>

namespace builto::terrain {

/// Решает, какие тайлы нужны вокруг игрока, в каком порядке их строить и когда менять старые на
/// новые, чтобы в земле ни на кадр не появилась дыра. Сам ничего не строит и потоков не заводит.
class TileStreamer {
public:
    /// Что изменилось на экране после очередного шага.
    struct Changes {
        std::vector<TileKey> shown;
        std::vector<TileKey> removed;
        std::vector<TileKey> discarded; ///< Построены, но устарели раньше, чем их показали.
    };

    /// Сообщить, где игрок. Дёшево, можно вызывать каждый кадр.
    void set_viewer(Coord x, Coord z);

    /// Тайл, который пора строить: сначала пустые места, потом уточнение уже видимой земли,
    /// и в обоих случаях ближайшее к игроку. Помечается как начатый.
    [[nodiscard]] std::optional<TileKey> take_next();

    /// Тайл построен. Вернёт false, если он уже не нужен и результат можно выбросить.
    [[nodiscard]] bool finish(const TileKey& key);

    /// Забрать накопленные изменения видимости.
    [[nodiscard]] Changes take_changes();

    /// Всё, что нужно вокруг текущего места, построено и показано.
    [[nodiscard]] bool settled() const noexcept;

private:
    enum class Stage { kQueued, kBuilding, kReady, kVisible };

    struct Tile {
        Stage stage = Stage::kQueued;
        bool wanted = true;
        bool fills_hole = false; ///< На этом месте пока вообще ничего не показано.
    };

    struct Centre {
        Coord x = 0;
        Coord z = 0;
        auto operator<=>(const Centre&) const = default;
    };

    void rebuild_wanted();
    void refresh_visibility();

    std::map<TileKey, Tile> tiles_;
    std::array<Centre, kLevelCount> centres_{};
    Coord viewer_x_ = 0;
    Coord viewer_z_ = 0;
    bool started_ = false;
    Changes changes_;
};

} // namespace builto::terrain
