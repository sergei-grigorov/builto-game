#include "builto/soil/loose_soil.hpp"

#include <doctest/doctest.h>

#include <algorithm>

using namespace builto;
using namespace builto::terrain;
using soil::LooseSoil;

namespace {

/// Вся земля участка: сколько ни пересыпай, она не меняется.
std::int64_t total(const TerrainStore& store, const NodeBox& box) {
    std::int64_t sum = 0;
    for (std::int64_t x = box.min.x; x <= box.max.x; ++x) {
        for (std::int64_t y = box.min.y; y <= box.max.y; ++y) {
            for (std::int64_t z = box.min.z; z <= box.max.z; ++z) {
                sum += store.occupied({x, y, z});
            }
        }
    }
    return sum;
}

int settle(LooseSoil& soil) {
    int ticks = 0;
    while (!soil.resting() && ticks < 5000) {
        soil.tick();
        // Сорвавшиеся комья падают туда же, куда их донёс бы мир.
        for (const soil::Spill& spill : soil.take_spills()) {
            REQUIRE(soil.pour(soil.rest_below(spill.over), spill.amount) == 0);
        }
        ++ticks;
    }
    return ticks;
}

std::int64_t ground(const TerrainStore& store, std::int64_t x, std::int64_t z) {
    return store.natural_height(x, z) / (kFinePerMetre / 4);
}

std::int64_t top(const TerrainStore& store, std::int64_t x, std::int64_t z, std::int64_t from) {
    std::int64_t y = from;
    while (store.occupied({x, y, z}) < kFullCell / 2) {
        --y;
    }
    return y;
}

} // namespace

TEST_CASE("Плотность и заполнение ячейки переходят друг в друга без потерь") {
    for (Fill fill = 0; fill <= kFullCell; ++fill) {
        CHECK(fill_of(density_of(fill)) == fill);
    }
}

TEST_CASE("Нетронутая земля в хранилище та же, что в генераторе") {
    const worldgen::HillsGenerator generator(1);
    TerrainStore store(generator);
    const std::int64_t y = ground(store, 5, -7);
    CHECK(store.occupied({5, y - 2, -7}) == kFullCell);
    CHECK(store.occupied({5, y + 3, -7}) == 0);
    const Density before = store.field({5, y, -7});
    store.set_loose({5, y + 8, -7}, 0); // Кусок заведён, но земля прежняя.
    store.refresh();
    CHECK(store.field({5, y, -7}) == before);
    CHECK(store.edited({5, y, -7}));
}

TEST_CASE("Высыпанная земля ложится горкой и не теряется") {
    TerrainStore store{worldgen::HillsGenerator(1)};
    LooseSoil soil(store);
    const std::int64_t y = ground(store, 0, 0);
    const NodeBox box{{-24, y - 12, -24}, {24, y + 30, 24}};
    const std::int64_t before = total(store, box);
    const std::int64_t amount = 2 * kFillPerCubicMetre;

    REQUIRE(soil.pour({0, y + 6, 0}, amount) == 0);
    const int ticks = settle(soil);
    MESSAGE("два кубометра улеглись за ", ticks, " тиков");
    CHECK(ticks < 40); // Куча не ползёт на глазах.
    CHECK(total(store, box) == before + amount);

    // Горка: в середине выше, чем с краёв, и склон не круче 45 градусов.
    const std::int64_t peak = top(store, 0, 0, y + 25);
    CHECK(peak - y >= 3);
    CHECK(peak - y <= 7);
    for (std::int64_t x = -10; x < 10; ++x) {
        CHECK(std::abs(top(store, x, 0, y + 25) - top(store, x + 1, 0, y + 25)) <= 1);
    }
}

TEST_CASE("Земля падает в яму и заполняет её вровень") {
    TerrainStore store{worldgen::HillsGenerator(1)};
    LooseSoil soil(store);
    const std::int64_t y = ground(store, 0, 0);
    std::int64_t dug = 0;
    for (std::int64_t x = -2; x <= 2; ++x) {
        for (std::int64_t z = -2; z <= 2; ++z) {
            for (std::int64_t depth = 0; depth < 6; ++depth) {
                const Node node{x, y - depth, z};
                dug += store.occupied(node);
                store.set_dense(node, density_of(0));
            }
        }
    }
    REQUIRE(soil.pour({0, y + 2, 0}, dug) == 0);
    settle(soil);
    CHECK(store.occupied({0, y - 3, 0}) == kFullCell);
    CHECK(top(store, 0, 0, y + 20) >= y - 1);
}

TEST_CASE("Лишившись опоры, рыхлая земля осыпается, а плотная держит стенку") {
    TerrainStore store{worldgen::HillsGenerator(1)};
    LooseSoil soil(store);
    const std::int64_t y = ground(store, 0, 0);
    // Столб рыхлой земли высотой 2 метра рассыпается.
    for (std::int64_t up = 1; up <= 8; ++up) {
        store.set_loose({0, y + up, 0}, kFullCell - store.occupied({0, y + up, 0}));
    }
    soil.wake({{0, y, 0}, {0, y + 8, 0}});
    settle(soil);
    CHECK(store.loose({0, y + 8, 0}) == 0);
    CHECK(store.loose({0, y + 4, 0}) == 0);
    // Плотная стенка рядом с пустотой стоит.
    CHECK(soil.resting());
    CHECK(store.occupied({6, y - 3, 0}) == kFullCell);
}

TEST_CASE("Кучи одинаковы на любом устройстве") {
    TerrainStore store{worldgen::HillsGenerator(1)};
    LooseSoil soil(store);
    const std::int64_t y = ground(store, 0, 0);
    REQUIRE(soil.pour({0, y + 6, 0}, kFillPerCubicMetre) == 0);
    REQUIRE(soil.pour({3, y + 9, -2}, kFillPerCubicMetre / 3) == 0);
    settle(soil);
    std::uint64_t hash = std::uint64_t{14695981039346656037U};
    for (std::int64_t x = -16; x <= 16; ++x) {
        for (std::int64_t z = -16; z <= 16; ++z) {
            for (std::int64_t up = -8; up <= 16; ++up) {
                hash = (hash ^ static_cast<std::uint64_t>(store.loose({x, y + up, z}))) *
                       std::uint64_t{1099511628211U};
            }
        }
    }
    CHECK(hash == std::uint64_t{0xBF78FCFF9081AE24U});
}

TEST_CASE("Снимок земли не меняется, когда мир меняется дальше") {
    TerrainStore store{worldgen::HillsGenerator(1)};
    const std::int64_t y = ground(store, 0, 0);
    const Node node{0, y - 2, 0};
    store.set_dense(node, density_of(10));
    const TerrainSnapshot snapshot = store.snapshot(NodeBox::around(node, 2));
    store.set_dense(node, density_of(200));
    bool found = false;
    for (const TerrainSnapshot::Piece& piece : snapshot.pieces()) {
        if (piece.key == Chunk::key_of(node)) {
            CHECK(fill_of(piece.chunk->dense[Chunk::index(node)]) == 10);
            found = true;
        }
    }
    CHECK(found);
    CHECK(store.occupied(node) == 200);
}
