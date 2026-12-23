#include "builto/world.hpp"

#include <cmath>
#include <doctest/doctest.h>
#include <set>

using namespace builto;

TEST_CASE("Мир из одного сида одинаков, из разных - разный") {
    const Generator a(7), b(7), c(8);
    int same = 0;
    for (int i = 0; i < 200; ++i) {
        const float x = static_cast<float>(i) * 37.5F, z = static_cast<float>(i) * -21.5F;
        CHECK(a.height(x, z) == b.height(x, z));
        same += std::fabs(a.height(x, z) - c.height(x, z)) < 0.01F ? 1 : 0;
    }
    CHECK(same < 60);
}

TEST_CASE("В мире есть все природные зоны, а начало - на суше") {
    for (const std::uint32_t seed : {1U, 2U, 3U, 77U, 2026U}) {
        const Generator g(seed);
        std::set<int> seen;
        for (int i = -60; i < 60; ++i)
            for (int j = -60; j < 60; ++j)
                seen.insert(g.column(static_cast<float>(i) * 90, static_cast<float>(j) * 90).biome);
        INFO("сид ", seed);
        CHECK(seen.size() >= 9);
        int land = 0;
        for (int i = -5; i <= 5; ++i)
            for (int j = -5; j <= 5; ++j)
                land +=
                    g.height(static_cast<float>(i) * 12, static_cast<float>(j) * 12) > 0 ? 1 : 0;
        CHECK(land > 40);
    }
}

TEST_CASE("Яма, насыпь и сохранение") {
    World w(5);
    float x = 0, z = 0;
    while (w.gen().height(x, z) < 3)
        x += 7;
    const float h = w.top(x, z);
    CHECK(h == doctest::Approx(w.gen().height(x, z)).epsilon(0.2));
    EditResult r;
    for (int i = 0; i < 4; ++i)
        r = w.dig({x, h - 0.5F * static_cast<float>(i), z}, 0.9F, 0.3F, 1);
    CHECK_FALSE(r.chunks.empty());
    CHECK(w.top(x, z) < h - 1.2F);
    const float pit = w.top(x, z);
    w.pour({x, h + 0.5F, z}, 0.9F, M_DIRT);
    CHECK(w.top(x, z) > pit + 0.2F);
    World copy(5);
    for (const ChunkKey k : w.edited()) {
        const auto d = w.save_chunk(k);
        copy.load_chunk(k, d.data(), d.size());
    }
    CHECK(copy.top(x, z) == doctest::Approx(w.top(x, z)));
    const MeshData m = w.build_chunk({static_cast<int>(std::floor(x / CHUNK)),
                                      static_cast<int>(std::floor(h / CHUNK)),
                                      static_cast<int>(std::floor(z / CHUNK))});
    CHECK(m.idx.size() > 300);
    for (const int i : m.idx)
        CHECK(static_cast<std::size_t>(i) < m.pos.size() / 3);
}

TEST_CASE("Насыпь ложится горкой, а не столбом") {
    World w(5);
    float x = 0, z = 0;
    while (w.gen().height(x, z) < 3)
        x += 7;
    const float h = w.top(x, z);
    w.pour({x, h + 1, z}, 1.5F, M_DIRT);
    const float peak = w.top(x, z) - h, side = w.top(x + 1, z) - w.gen().height(x + 1, z);
    CHECK(peak > 0.4F);
    CHECK(peak < 1.6F);
    CHECK(side > 0.1F);
}

TEST_CASE("Киркой камень берётся, лопатой нет; широкий свод слабый, узкий держит") {
    World w(9);
    float x = 0, z = 0;
    while (w.gen().height(x, z) < 6)
        x += 9;
    const float y = w.top(x, z) - 9;
    const EditResult soft = w.dig({x, y, z}, 1, 0.3F, 1);
    const EditResult hard = w.dig({x, y, z}, 1, 0.7F, 1);
    CHECK(soft.blocked > 0);
    CHECK(hard.chunks.size() > 0);
    const Roof narrow = w.roof({x, y, z});
    REQUIRE(narrow.found);
    CHECK(narrow.span < narrow.limit);
    for (int i = -8; i <= 8; ++i)
        for (int j = -8; j <= 8; ++j)
            w.dig({x + static_cast<float>(i), y, z + static_cast<float>(j)}, 1.2F, 0.7F, 1);
    const Roof wide = w.roof({x, y, z});
    REQUIRE(wide.found);
    CHECK(wide.span > wide.limit);
}

TEST_CASE("Канал от воды затапливается, колодец доходит до воды") {
    World w(3);
    float x = 0;
    while (w.gen().height(x, 0) > 0)
        x += 1;
    const float sea = x;
    CHECK(w.water_level(sea + 1, 0) > -900);
    x = sea - 2;
    for (float t = 0; t < 14; t += 1)
        for (float y = w.top(x - t, 0); y > -1.6F; y -= 0.6F)
            w.dig({x - t, y, 0.5F}, 1.0F, 1, 1);
    w.flood(x - 7, 0, 9);
    CHECK(w.water_level(x - 10, 0.5F) == doctest::Approx(0.0F));
    // Колодец.
    float cx = 0;
    while (w.gen().height(cx, 300) < 5)
        cx -= 11;
    const Column c = w.gen().column(cx, 300);
    for (float y = c.height; y > c.table - 1.5F; y -= 0.5F)
        w.dig({cx, y, 300}, 0.9F, 1, 1);
    w.flood(cx, 300, 1.5F);
    CHECK(w.water_level(cx, 300) == doctest::Approx(c.table).epsilon(0.1));
}
