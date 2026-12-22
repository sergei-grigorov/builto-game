#include "builto/terrain/tile_streamer.hpp"

#include <doctest/doctest.h>

#include <cmath>
#include <random>
#include <set>

using builto::Coord;
using builto::metres;
using namespace builto::terrain;

namespace {

/// Экран, собранный только из событий: проверяет то, что увидит игрок.
struct Screen {
    std::set<TileKey> visible;

    void apply(TileStreamer& streamer) {
        const TileStreamer::Changes changes = streamer.take_changes();
        for (const TileKey& key : changes.removed) {
            REQUIRE(visible.erase(key) == 1);
        }
        for (const TileKey& key : changes.shown) {
            REQUIRE(visible.insert(key).second);
        }
    }

    [[nodiscard]] int covering(Coord x, Coord z) const {
        int count = 0;
        for (const TileKey& key : visible) {
            const Coord size = tile_size(key.level);
            count += (builto::floor_div(x, size) == key.x && builto::floor_div(z, size) == key.z);
        }
        return count;
    }

    /// Каждая точка вокруг игрока накрыта ровно одним тайлом: ни дыр, ни двойной земли.
    void check_cover(Coord x, Coord z, Coord radius) const {
        for (Coord dx = -radius; dx <= radius; dx += metres(4)) {
            for (Coord dz = -radius; dz <= radius; dz += metres(4)) {
                REQUIRE(covering(x + dx, z + dz) == 1);
            }
        }
    }
};

void build_all(TileStreamer& streamer) {
    while (const auto key = streamer.take_next()) {
        REQUIRE(streamer.finish(*key));
    }
}

} // namespace

TEST_CASE("Пересечение тайлов разных уровней") {
    CHECK(overlaps({0, 0, 0}, {1, 0, 0}));
    CHECK(overlaps({0, 1, 1}, {1, 0, 0}));
    CHECK_FALSE(overlaps({0, 2, 0}, {1, 0, 0}));
    CHECK(overlaps({0, -1, -1}, {1, -1, -1}));
    CHECK_FALSE(overlaps({0, 0, 0}, {1, -1, -1}));
}

TEST_CASE("Первым строится то, что под ногами") {
    TileStreamer streamer;
    streamer.set_viewer(metres(3), metres(3));
    const auto first = streamer.take_next();
    REQUIRE(first.has_value());
    CHECK(*first == TileKey{0, 0, 0});
}

TEST_CASE("Вокруг игрока сплошная земля на 190 метров") {
    for (const Coord place : {Coord{0}, metres(-1000), metres(777'777)}) {
        TileStreamer streamer;
        Screen screen;
        streamer.set_viewer(place, -place);
        CHECK_FALSE(streamer.settled());
        build_all(streamer);
        CHECK(streamer.settled());
        screen.apply(streamer);
        screen.check_cover(place, -place, metres(190));
        CHECK(screen.visible.size() == 64 + 3 * 48);
    }
}

TEST_CASE("Когда игрок идёт, а стройка отстаёт, в земле нет дыр") {
    std::mt19937 random(7);
    TileStreamer streamer;
    Screen screen;
    double x = 0;
    double z = 0;
    double heading = 0;
    streamer.set_viewer(0, 0);
    build_all(streamer);
    screen.apply(streamer);

    std::vector<TileKey> in_flight;
    for (int step = 0; step < 1500; ++step) {
        heading += (static_cast<int>(random() % 100) - 50) * 0.01;
        x += std::cos(heading) * 1.5;
        z += std::sin(heading) * 1.5;
        const auto viewer_x = static_cast<Coord>(x * builto::kUnitsPerMetre);
        const auto viewer_z = static_cast<Coord>(z * builto::kUnitsPerMetre);
        streamer.set_viewer(viewer_x, viewer_z);
        for (std::size_t i = in_flight.size(); i < 4; ++i) {
            if (const auto key = streamer.take_next()) {
                in_flight.push_back(*key);
            }
        }
        // Задачи завершаются по одной и не по порядку, как в настоящих потоках.
        if (!in_flight.empty()) {
            const std::size_t pick = random() % in_flight.size();
            (void)streamer.finish(in_flight[pick]);
            in_flight.erase(in_flight.begin() + static_cast<std::ptrdiff_t>(pick));
        }
        screen.apply(streamer);
        if (step % 25 == 0) {
            screen.check_cover(viewer_x, viewer_z, metres(60));
        }
    }
}

TEST_CASE("О каждом построенном тайле сообщают: показан или выброшен") {
    TileStreamer streamer;
    streamer.set_viewer(0, 0);
    build_all(streamer);
    (void)streamer.take_changes();
    std::set<TileKey> built;
    // Игрок уходит и сразу возвращается: часть новой земли готова, но показать её не успели.
    streamer.set_viewer(metres(40), 0);
    for (int i = 0; i < 5; ++i) {
        const auto key = streamer.take_next();
        REQUIRE(key.has_value());
        REQUIRE(streamer.finish(*key));
        built.insert(*key);
    }
    streamer.set_viewer(0, 0);
    build_all(streamer);
    const TileStreamer::Changes changes = streamer.take_changes();
    for (const TileKey& key : changes.shown) {
        built.erase(key);
    }
    for (const TileKey& key : changes.discarded) {
        built.erase(key);
    }
    CHECK(built.empty());
    CHECK(streamer.settled());
}

TEST_CASE("Топтание на границе не вызывает перестройку") {
    TileStreamer streamer;
    streamer.set_viewer(metres(7), 0);
    build_all(streamer);
    for (int i = 0; i < 20; ++i) {
        streamer.set_viewer(metres(i % 2 == 0 ? 7 : 9), 0);
        CHECK_FALSE(streamer.take_next().has_value());
    }
}
