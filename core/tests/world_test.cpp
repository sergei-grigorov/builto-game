#include "builto/neat.hpp"
#include "builto/relief.hpp"
#include "builto/thin.hpp"
#include "builto/world.hpp"
#include <atomic>
#include <chrono>
#include <thread>

#include <algorithm>
#include <array>
#include <cmath>
#include <doctest/doctest.h>
#include <map>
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
        CHECK(land > 20);
    }
}

TEST_CASE("Река и озеро пресные до самого берега, море солёное") {
    for (const unsigned seed : {22909805U, 7U, 4242U}) {
        const Generator g(seed);
        int river = 0, bank = 0, lake = 0, sea = 0, wrong = 0;
        for (int i = -150; i <= 150; ++i)
            for (int j = -150; j <= 150; ++j) {
                const Column c = g.column(static_cast<float>(i) * 11, static_cast<float>(j) * 11);
                if (c.height > -0.2F)
                    continue;
                if (c.height < -9)
                    wrong += c.salt ? 0 : 1; // таких глубоких рек и озёр не бывает
                sea += c.salt ? 1 : 0;
                river += !c.salt && c.river > 0.5F ? 1 : 0;
                bank += !c.salt && c.river > 0 && c.river < 0.3F ? 1 : 0;
                lake += !c.salt && c.river <= 0 ? 1 : 0;
            }
        CAPTURE(seed);
        CAPTURE(sea);
        CAPTURE(lake);
        CHECK(wrong == 0);
        CHECK(river > 100);
        CHECK(bank > 3);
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
    CHECK(w.split({static_cast<int>(std::floor(x / CHUNK)), static_cast<int>(std::floor(h / CHUNK)),
                   static_cast<int>(std::floor(z / CHUNK))}));
    const MeshData m = w.build_part({static_cast<int>(std::floor(x / CHUNK * 2)),
                                     static_cast<int>(std::floor((h - 1) / CHUNK * 2)),
                                     static_cast<int>(std::floor(z / CHUNK * 2))});
    CHECK(m.idx.size() > 300);
    for (const int i : m.idx)
        CHECK(static_cast<std::size_t>(i) < m.pos.size() / 3);
}

TEST_CASE("Под прыжками нетронутая земля не проседает, а насыпь утаптывается") {
    World w(7);
    float x = 0, z = 0;
    for (int i = 0; i < 4000 && !(w.height(x, z) > 3 && w.height(x, z) < 30); ++i)
        x += 7;
    const float h = w.top(x, z);
    for (int i = 0; i < 20; ++i)
        w.pack({x, h, z}, 0.9F);
    CHECK(w.top(x, z) == doctest::Approx(h));
    w.pour({x, h + 0.2F, z}, 0.6F, M_DIRT);
    const float heap = w.top(x, z);
    CHECK(heap > h + 0.1F);
    for (int i = 0; i < 4; ++i)
        w.pack({x, heap, z}, 0.9F);
    CHECK(w.top(x, z) < heap - 0.05F);
}

TEST_CASE("От ямки у моря дёрн вокруг не превращается в песок") {
    // Доля травы на поверхности у этого места: среднее по вершинам в двух шагах.
    const auto grass = [](const World& w, float x, float y, float z) {
        const ChunkKey k{static_cast<std::int32_t>(std::floor(x / CHUNK)),
                         static_cast<std::int32_t>(std::floor(y / CHUNK)),
                         static_cast<std::int32_t>(std::floor(z / CHUNK))};
        const auto sum = [&](const MeshData& m, float ox, float oz) {
            std::pair<float, int> out{0.0F, 0};
            for (std::size_t v = 0; v < m.pos.size() / 3; ++v)
                if (std::hypot(ox + m.pos[v * 3] - x, oz + m.pos[v * 3 + 2] - z) < 2) {
                    out.first += m.uv[v * 2];
                    ++out.second;
                }
            return out;
        };
        std::pair<float, int> all{0.0F, 0};
        const auto add = [&](const std::pair<float, int>& q) {
            all.first += q.first;
            all.second += q.second;
        };
        if (!w.split(k))
            add(sum(w.build_chunk(k), static_cast<float>(k.x) * CHUNK,
                    static_cast<float>(k.z) * CHUNK));
        else
            for (int i = 0; i < 8; ++i) {
                const ChunkKey p{k.x * 2 + (i & 1), k.y * 2 + (i >> 2), k.z * 2 + ((i >> 1) & 1)};
                add(sum(w.build_part(p), static_cast<float>(p.x) * CHUNK * 0.5F,
                        static_cast<float>(p.z) * CHUNK * 0.5F));
            }
        return all.second > 0 ? all.first / static_cast<float>(all.second) : -1.0F;
    };
    World w(7);
    w.set_soft(true);
    int seen = 0;
    for (int i = 0; i < 90000 && seen < 6; ++i) {
        const float x = static_cast<float>(i % 300) * 9 - 1350,
                    z = static_cast<float>(i / 300) * 9 - 1350;
        const Column c = w.gen().column(x, z);
        const float b = w.gen().beach(x, z, c), y = w.top(x, z);
        if (c.height < 0.5F || c.rock > 0.1F || b < 0.10F || b > 0.30F ||
            w.material(x, y - 0.15F, z) != M_SAND)
            continue;
        const float was = grass(w, x, y, z);
        if (was < 0.6F)
            continue;
        ++seen;
        // Копнули в четырёх шагах, в том же куске.
        const float mid = (std::floor(x / CHUNK) + 0.5F) * CHUNK, dx = x < mid ? 5.0F : -5.0F;
        w.dig({x + dx, w.top(x + dx, z), z}, 0.6F, 0.9F, 1);
        CAPTURE(x);
        CAPTURE(z);
        CHECK(grass(w, x, y, z) > was - 0.15F);
    }
    CHECK(seen > 2);
}

TEST_CASE("Берег у новых миров пологий и песчаный, а старые миры не меняются") {
    const Generator old_g(5, 1), new_g(5, 2);
    int shore = 0, sand = 0, steep_old = 0, steep_new = 0;
    for (int i = -200; i < 200; ++i)
        for (int j = -40; j < 40; ++j) {
            const float x = static_cast<float>(i) * 3, z = static_cast<float>(j) * 15;
            const Column c = new_g.column(x, z);
            const float a = old_g.height(x, z), b = new_g.height(x, z);
            steep_old +=
                std::fabs(a) < 0.4F && std::fabs(old_g.height(x + 1, z) - a) > 0.45F ? 1 : 0;
            steep_new +=
                std::fabs(b) < 0.4F && std::fabs(new_g.height(x + 1, z) - b) > 0.45F ? 1 : 0;
            if (b > -0.3F && b < 0.3F && c.biome != B_SWAMP && c.biome != B_TUNDRA) {
                ++shore;
                sand += new_g.material(x, b - 0.2F, z, c) == M_SAND ? 1 : 0;
            }
        }
    REQUIRE(shore > 20);
    CHECK(sand > shore * 9 / 10);
    CHECK(steep_new * 2 <= steep_old);
}

TEST_CASE("Вода знает глубину: у берега мелко, на суше меньше нуля") {
    const World w(3);
    int x = 0;
    while (w.gen().height(static_cast<float>(x), 0) > 0)
        ++x;
    const auto tile = w.water_tile(static_cast<int>(std::floor(static_cast<float>(x) / 16)), 0);
    REQUIRE(!tile.empty());
    bool dry = false, wet = false;
    for (const WaterQuad& q : tile)
        for (std::size_t k = 0; k < 4; ++k) {
            const float h = w.gen().height(q.x + q.size * static_cast<float>(k & 1U),
                                           q.z + q.size * static_cast<float>(k >> 1U));
            CHECK(q.depth[k] == doctest::Approx(q.level - h).epsilon(0.01));
            dry = dry || q.depth[k] < 0;
            wet = wet || q.depth[k] > 0;
        }
    CHECK(dry);
    CHECK(wet);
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
    // Место, где на девяти метрах вокруг сплошной камень: на прибрежной равнине там ещё земля.
    const auto rock = [&](float px, float pz) {
        const Column c = w.gen().column(px, pz);
        for (int i = 0; i < 27; ++i) {
            const float qx = px + static_cast<float>(i % 3 - 1) * 4,
                        qy = c.height - 7 - static_cast<float>(i / 9) * 2,
                        qz = pz + static_cast<float>(i / 3 % 3 - 1) * 4;
            if (w.density(qx, qy, qz) < 0.5F || material_hardness(w.material(qx, qy, qz)) < 0.35F)
                return false;
        }
        return c.height > 6;
    };
    while (!rock(x, z))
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

TEST_CASE("Соседние части ямы сходятся край в край") {
    World w(5);
    float x = 0, z = 0;
    while (w.gen().height(x, z) < 3)
        x += 7;
    // Яма ровно на стыке двух частей.
    const float edge = std::round(x / 8) * 8, h = w.gen().height(edge, z);
    for (int i = 0; i < 5; ++i)
        w.dig({edge + 0.3F, h - 0.4F * static_cast<float>(i), z}, 1.1F, 0.6F, 1);
    const auto cell8 = [](float v) { return static_cast<int>(std::floor(v / 8)); };
    const int px = cell8(edge + 1);
    int near = 0, lost = 0;
    for (int y = cell8(h - 3); y <= cell8(h); ++y) {
        const MeshData a = w.build_part({px - 1, y, cell8(z)}), b = w.build_part({px, y, cell8(z)});
        // Открытый край правой части слева виден и левой: те же вершины с точностью до округления.
        std::map<std::pair<int, int>, int> uses;
        for (std::size_t i = 0; i < b.idx.size(); i += 3)
            for (std::size_t k = 0; k < 3; ++k) {
                const int p = b.idx[i + k], q = b.idx[i + (k + 1) % 3];
                ++uses[{std::min(p, q), std::max(p, q)}];
            }
        std::set<int> rim;
        for (const auto& [e, n] : uses)
            if (n == 1)
                rim.insert({e.first, e.second});
        for (const int v : rim) {
            const auto i = static_cast<std::size_t>(v) * 3;
            if (b.pos[i] > 0.3F || b.pos[i + 1] < 0.6F || b.pos[i + 1] > 7.4F ||
                b.pos[i + 2] < 0.6F || b.pos[i + 2] > 7.4F)
                continue;
            ++near;
            float best = 9;
            for (std::size_t j = 0; j < a.pos.size(); j += 3)
                best =
                    std::min(best, std::hypot(a.pos[j] - 8 - b.pos[i], a.pos[j + 1] - b.pos[i + 1],
                                              a.pos[j + 2] - b.pos[i + 2]));
            lost += best > 0.004F ? 1 : 0;
        }
    }
    CHECK(near > 20);
    CHECK(lost == 0);
}

TEST_CASE("Вдали земля рисуется реже, но край куска и форма остаются") {
    const World w(7);
    std::size_t full = 0, first = 0, second = 0;
    for (int x = -2; x < 2; ++x)
        for (int z = -2; z < 2; ++z)
            for (int y = -1; y < 3; ++y) {
                const MeshData m = w.build_chunk({x, y, z});
                const auto t = thin(m, {0.03F, 0.07F});
                if (t.empty())
                    continue;
                full += m.idx.size();
                first += t[0].size();
                second += t[1].size();
                // Рёбра на краю (по одному треугольнику) те же самые.
                auto rim = [](const std::vector<std::int32_t>& idx) {
                    std::map<std::pair<int, int>, int> n;
                    for (std::size_t i = 0; i < idx.size(); i += 3)
                        for (std::size_t k = 0; k < 3; ++k) {
                            const int a = idx[i + k], b = idx[i + (k + 1) % 3];
                            ++n[{std::min(a, b), std::max(a, b)}];
                        }
                    std::set<std::pair<int, int>> out;
                    for (const auto& [e, c] : n)
                        if (c == 1)
                            out.insert(e);
                    return out;
                };
                CHECK(rim(m.idx) == rim(t[0]));
                CHECK(rim(m.idx) == rim(t[1]));
            }
    MESSAGE("треугольников ", full / 3, " -> ", first / 3, " -> ", second / 3);
    CHECK(second < first);
    CHECK(first * 2 < full);
}

TEST_CASE("Для показа треугольники те же до единого, а общих вершин видеочип считает меньше") {
    const World w(7);
    const auto sorted = [](const std::vector<std::int32_t>& idx) {
        std::vector<std::array<std::int32_t, 3>> out;
        for (std::size_t i = 0; i < idx.size(); i += 3)
            out.push_back({idx[i], idx[i + 1], idx[i + 2]});
        std::sort(out.begin(), out.end());
        return out;
    };
    // Сколько вершин посчитает чип, который помнит шестнадцать последних.
    const auto cost = [](const std::vector<std::int32_t>& idx, std::size_t count) {
        std::vector<long> at(count, -1000);
        long n = 0;
        for (const std::int32_t i : idx)
            if (n - at[static_cast<std::size_t>(i)] >= 16)
                at[static_cast<std::size_t>(i)] = n++;
        return n;
    };
    long was = 0, now = 0, tris = 0;
    double us = 0, build = 0;
    int chunks = 0;
    const auto look = [&](const std::vector<std::int32_t>& idx, std::size_t count) {
        const auto from = std::chrono::steady_clock::now();
        const auto got = neat(idx, count);
        us += std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now() - from)
                  .count();
        CHECK(sorted(got) == sorted(idx));
        was += cost(idx, count);
        now += cost(got, count);
        tris += static_cast<long>(idx.size() / 3);
    };
    for (int x = -2; x < 2; ++x)
        for (int z = -2; z < 2; ++z)
            for (int y = -1; y < 3; ++y) {
                const auto from = std::chrono::steady_clock::now();
                const MeshData m = w.build_chunk({x, y, z});
                const auto far = thin(m, {0.03F, 0.07F});
                build += std::chrono::duration<double, std::micro>(
                             std::chrono::steady_clock::now() - from)
                             .count();
                chunks += m.idx.empty() ? 0 : 1;
                look(m.idx, m.pos.size() / 3);
                for (const auto& t : far)
                    look(t, m.pos.size() / 3);
            }
    MESSAGE("кусков ", chunks, ", мкс на кусок: сборка с прореживанием ", build / chunks,
            ", порядок ", us / chunks);
    const MeshData far = w.build_far(0.0F, 0.0F, 128.0F, 48);
    look(far.idx, far.pos.size() / 3);
    MESSAGE("вершин на треугольник ", static_cast<double>(was) / static_cast<double>(tris), " -> ",
            static_cast<double>(now) / static_cast<double>(tris));
    CHECK(now * 5 < was * 4);
    // Пустая сетка, один треугольник, выродившийся и дважды тот же.
    CHECK(neat({}, 0).empty());
    CHECK(neat({0, 1, 2}, 3) == std::vector<std::int32_t>{0, 1, 2});
    const std::vector<std::int32_t> odd{0, 1, 2, 2, 2, 1, 0, 1, 2, 3, 4, 5};
    CHECK(sorted(neat(odd, 6)) == sorted(odd));
}

TEST_CASE("Реки новых миров глубокие по всей длине, у старта есть и река, и море") {
    for (const std::uint32_t seed : {1U, 7U, 12U, 2026U}) {
        const Generator g(seed);
        int river = 0, sea = 0, shoal = 0;
        for (int i = -90; i < 90; ++i)
            for (int j = -90; j < 90; ++j) {
                const Column c = g.column(static_cast<float>(i) * 20, static_cast<float>(j) * 20);
                if (c.river > 0.9F) {
                    ++river;
                    shoal += c.height > -1.4F ? 1 : 0;
                } else if (c.height < -4)
                    ++sea;
            }
        INFO("сид ", seed);
        CHECK(shoal < 3);
        CHECK(river > 20);
        CHECK(sea > 20);
    }
}

TEST_CASE("Берег реки пологий, с песчаной полосой, а старые миры не меняются") {
    for (const std::uint32_t seed : {1U, 7U, 12U}) {
        const Generator g(seed), old(seed, 3);
        int banks = 0, steep = 0, sand = 0;
        double was = 0, now = 0;
        for (int i = -300; i < 300; ++i)
            for (int j = -60; j < 60; ++j) {
                const float x = static_cast<float>(i) * 3, z = static_cast<float>(j) * 15;
                const Column c = g.column(x, z);
                float half = 0;
                const float d = g.river_at(x, z, half) - half;
                if (c.height < 0.05F || c.height > 0.6F || d < 0 || d > 8)
                    continue;
                const auto slope = [&](const Generator& q) {
                    return std::hypot(q.height(x + 1, z) - q.height(x - 1, z),
                                      q.height(x, z + 1) - q.height(x, z - 1)) /
                           2;
                };
                ++banks;
                const float s = slope(g);
                now += s;
                was += slope(old);
                steep += s > 0.45F ? 1 : 0;
                sand += g.beach(x, z, c) > 0.36F || c.biome == B_BEACH ? 1 : 0;
            }
        INFO("сид ", seed, " берегов ", banks, " круто ", steep, " песок ", sand, " уклон ",
             now / banks, " был ", was / banks);
        CHECK(banks > 60);
        CHECK(steep * 20 < banks);
        CHECK(sand * 10 > banks * 8);
        CHECK(now / banks < 0.2);
    }
}

TEST_CASE("У пятой версии берег просторный, а холмы и горы никуда не делись") {
    for (const std::uint32_t seed : {1U, 7U, 12345U}) {
        const Generator g(seed), old(seed, 4);
        int coast = 0, steep = 0, was = 0, high = 0, high_was = 0, land = 0;
        for (int i = -100; i < 100; ++i)
            for (int j = -400; j < 400; ++j) {
                const float x = static_cast<float>(i) * 20, z = static_cast<float>(j) * 5;
                const auto rise = [&](const Generator& q) {
                    float most = 0;
                    for (int k = 0; k < 8; ++k) {
                        const float a = static_cast<float>(k) * 0.785F;
                        most = std::max(most, q.height(x + 14 * std::cos(a), z + 14 * std::sin(a)));
                    }
                    return most > 5;
                };
                const float h = g.height(x, z), o = old.height(x, z);
                land += h > 0 ? 1 : 0;
                high += h > 20 ? 1 : 0;
                high_was += o > 20 ? 1 : 0;
                if (h > 0 && h < 0.6F) {
                    ++coast;
                    steep += rise(g) ? 1 : 0;
                }
                if (o > 0 && o < 0.6F)
                    was += rise(old) ? 1 : 0;
            }
        INFO("сид ", seed, " кромки ", coast, " круто ", steep, " было ", was, " высоко ", high,
             " было ", high_was, " суши ", land);
        CHECK(coast > 300);
        CHECK(steep * 25 < coast);
        CHECK(steep <= was);
        CHECK(high * 2 > high_was);
    }
}

TEST_CASE("Дорога ложится на землю отрезками, край рваный, а сохранять в мире нечего") {
    World w(7);
    CHECK(w.road(100, 100) == 0.0F);
    w.set_roads(3, {80, 100, 120, 100, 2.5F});
    CHECK(w.road(100, 100) > 0.95F);
    CHECK(w.road(100, 101) > 0.8F);
    CHECK(w.road(100, 106) == 0.0F);
    CHECK(w.edited().empty());
    w.set_roads(4, {100, 80, 100, 120, 1.0F});
    CHECK(w.road(100, 118) > 0.6F);
    w.set_roads(3, {});
    CHECK(w.road(112, 100) == 0.0F);
    CHECK(w.road(100, 118) > 0.6F);
}

TEST_CASE("Валун с обочины на дорогу не вылезает, а дереву у самого края стоять можно") {
    World w(7);
    w.set_roads(3, {80, 100, 120, 100, 2.5F});
    const auto at = [&](float z, int kind) {
        return w.on_road(Scatter{100, 0, z, 1, 0, 0, kind, 1});
    };
    CHECK(at(100, 0));
    CHECK_FALSE(at(103.5F, 0));
    CHECK(at(103.5F, 16));
    CHECK_FALSE(at(105.5F, 16));
}

TEST_CASE("Проба с памятью отвечает то же, что сам мир: и внутри короба, и снаружи, и в яме") {
    World w(7);
    const float top = w.top(40, 40);
    w.dig({40, top - 1, 40}, 2.5F, 0.98F, 1);
    World::Probe probe(w, {32, top - 8, 32}, {48, top + 8, 48});
    int bad = 0;
    for (int i = 0; i < 4000; ++i) {
        const auto k = [i](int step, int n) { return static_cast<float>(i * step % n) / 97.0F; };
        const float x = 31 + k(37, 1800), y = top - 9 + k(53, 1800), z = 31 + k(71, 1800);
        bad += probe.density(x, y, z) == w.density(x, y, z) ? 0 : 1;
    }
    CHECK(bad == 0);
}

TEST_CASE("Копка в пещере не открывает щель у нетронутого соседа: крайние вершины у них общие") {
    World w(288684910U, 6);
    // Природная пещера: порода вокруг неё негладкая, и мелкая сетка расходится с крупной сильнее
    // всего.
    const Vec3 at{826.00F, -0.20F, 299.00F};
    CHECK(w.density(at.x, at.y + 0.6F, at.z) < 0);
    const EditResult r = w.dig(at, 0.7F, 0.98F, 1);
    const auto open = [](const MeshData& m) {
        std::map<std::pair<int, int>, int> uses;
        for (std::size_t i = 0; i < m.idx.size(); i += 3)
            for (std::size_t k = 0; k < 3; ++k)
                ++uses[std::minmax({m.idx[i + k], m.idx[i + (k + 1) % 3]})];
        std::set<int> rim;
        for (const auto& [e, n] : uses)
            if (n == 1)
                rim.insert({e.first, e.second});
        return rim;
    };
    int near = 0, lost = 0;
    const auto look = [&](const MeshData& a, const MeshData& b, std::array<float, 3> off,
                          std::size_t axis, bool low) {
        // a - мелкая часть, b - её нетронутый сосед, off - где b относительно a.
        for (const int v : open(b)) {
            std::array<float, 3> p{};
            bool ok = true;
            for (std::size_t k = 0; k < 3; ++k) {
                p[k] = b.pos[static_cast<std::size_t>(v) * 3 + k] + off[k];
                ok =
                    ok && (k == axis ? p[k] > (low ? -0.55F : 7.45F) && p[k] < (low ? 0.05F : 8.05F)
                                     : p[k] > 1 && p[k] < 7);
            }
            if (!ok)
                continue;
            ++near;
            float best = 9;
            for (std::size_t j = 0; j < a.pos.size(); j += 3)
                best = std::min(
                    best, std::hypot(a.pos[j] - p[0], a.pos[j + 1] - p[1], a.pos[j + 2] - p[2]));
            lost += best > 0.02F ? 1 : 0;
        }
    };
    const auto up = [](int v) { return v >= 0 ? v / 2 : -((1 - v) / 2); };
    for (const ChunkKey& k : r.parts)
        for (std::size_t axis = 0; axis < 3; ++axis)
            for (const int d : {-1, 1}) {
                ChunkKey n = k;
                (axis == 0 ? n.x : axis == 1 ? n.y : n.z) += d;
                const ChunkKey c{up(n.x), up(n.y), up(n.z)};
                if (w.split(c))
                    continue;
                const auto off = [](int part, int chunk) {
                    return static_cast<float>(chunk * 2 - part) * 8;
                };
                look(w.build_part(k), w.build_chunk(c),
                     {off(k.x, c.x), off(k.y, c.y), off(k.z, c.z)}, axis, d < 0);
            }
    MESSAGE("общих вершин ", near, ", без пары ", lost);
    CHECK(near > 20);
    CHECK(lost * 50 <= near);
}

TEST_CASE("На береговых обрывчиках песок не белеет: доли травы и песка вместе не больше единицы") {
    World w(7, 3);
    int coast = 0, white = 0;
    for (int cx = -24; cx < 24; ++cx)
        for (int cz = -24; cz < 24; ++cz) {
            const MeshData m = w.build_part({cx, 0, cz});
            for (std::size_t i = 0; i * 2 < m.uv.size(); ++i) {
                const float grass = m.uv[i * 2], sand = m.uv2[i * 2];
                if (grass <= 0.01F || sand <= 0.01F || sand > 1.0F)
                    continue;
                ++coast;
                white += grass + sand > 1.03F ? 1 : 0;
            }
        }
    INFO("береговых вершин ", coast, " белых ", white);
    CHECK(coast > 500);
    CHECK(white == 0);
}

namespace {
/// Ровное место с дёрном не у самой воды.
Vec3 meadow(const World& w) {
    for (int i = 0; i < 4000; ++i) {
        const float r = 6.0F * std::sqrt(static_cast<float>(i)), a = 2.4F * static_cast<float>(i),
                    x = r * std::cos(a), z = r * std::sin(a), h = w.gen().height(x, z);
        if (h < 3 || w.material(x, h - 0.15F, z) != M_TURF)
            continue;
        float most = 0;
        for (int k = 0; k < 8; ++k) {
            const float t = 0.785F * static_cast<float>(k);
            most = std::max(
                most, std::fabs(w.gen().height(x + 3 * std::cos(t), z + 3 * std::sin(t)) - h));
        }
        if (most < 0.35F)
            return {x, h, z};
    }
    return {};
}
TEST_CASE("Высота в пустыне - всегда число") {
    // Шум изредка чуть больше единицы, и корень из отрицательного портил землю дюн: дыра или пятно
    // без света.
    const World w(3, 7);
    for (int j = 0; j < 40; ++j)
        for (int i = 0; i < 40; ++i)
            CHECK(std::isfinite(w.gen().height(200.0F + static_cast<float>(i) * 2,
                                               -640.0F + static_cast<float>(j) * 2)));
}
} // namespace

TEST_CASE("Дёрн срезается с первого удара: под лопатой сразу земля, а вокруг трава цела") {
    World w(7);
    const Vec3 p = meadow(w);
    REQUIRE(p.y > 0);
    w.dig({p.x, p.y - 0.22F, p.z}, 0.52F, 0.3F, 1.0F);
    const float y = w.top(p.x, p.z);
    CHECK(y < p.y - 0.1F);
    CHECK(w.material(p.x, y - 0.12F, p.z) != M_TURF);
    CHECK(w.material(p.x + 2.5F, w.top(p.x + 2.5F, p.z) - 0.12F, p.z) == M_TURF);
}

TEST_CASE("Копнули - дёрн снят только там, где земля ушла вниз, а не заплатами вокруг") {
    int off = 0;
    for (const std::uint32_t seed : {7U, 11U, 42U}) {
        World w(seed), v(seed);
        const Vec3 p = meadow(w);
        for (int i = 0; i < 3; ++i)
            v.dig({p.x, p.y - 0.35F * static_cast<float>(i), p.z}, 0.9F, 0.3F, 1.0F);
        for (int i = -6; i <= 6; ++i)
            for (int j = -6; j <= 6; ++j) {
                const float x = (std::round(p.x / VOX) + static_cast<float>(i)) * VOX,
                            z = (std::round(p.z / VOX) + static_cast<float>(j)) * VOX;
                const float was = w.top(x, z), now = v.top(x, z);
                if (now > was - 0.02F && w.material(x, was - 0.1F, z) == M_TURF &&
                    v.material(x, now - 0.1F, z) != M_TURF)
                    ++off;
            }
    }
    CHECK(off <= 2); // у самой кромки одна-две точки спорные, а заплаты - это десятки
}

TEST_CASE("Устье пещеры: трава кончается у края, а не лоскутами на дне") {
    World w(7);
    w.set_soft(true);
    int found = 0;
    for (int i = -60; i < 60 && found < 3; ++i)
        for (int j = -60; j < 60 && found < 3; ++j) {
            const float x = static_cast<float>(i) * 4, z = static_cast<float>(j) * 4;
            const Column c = w.gen().column(x, z);
            if (!w.gen().mouth(x, z, c, VOX) || c.height - w.top(x, z) < 1.0F)
                continue;
            ++found;
            const auto cx = static_cast<std::int32_t>(std::floor(x / CHUNK)),
                       cz = static_cast<std::int32_t>(std::floor(z / CHUNK));
            const std::vector<std::uint8_t> map = w.lawn(cx, cz);
            const auto u = static_cast<std::size_t>((x / CHUNK - static_cast<float>(cx)) * LAWN),
                       q = static_cast<std::size_t>((z / CHUNK - static_cast<float>(cz)) * LAWN);
            CHECK(map[(q * LAWN + u) * 4] < 90);
            const MeshData m =
                w.build_chunk({cx, static_cast<std::int32_t>(std::floor(c.height / CHUNK)), cz});
            for (std::size_t k = 0; k < m.pos.size() / 3; ++k) {
                const float px = m.pos[k * 3] + static_cast<float>(cx) * CHUNK,
                            pz = m.pos[k * 3 + 2] + static_cast<float>(cz) * CHUNK,
                            py = m.pos[k * 3 + 1] + std::floor(c.height / CHUNK) * CHUNK;
                const Column at = w.gen().column(px, pz);
                if (at.rock < 0.2F && at.height > 4 && at.height - py > 0.7F)
                    CHECK(m.uv[k * 2] < 0.3F);
            }
        }
    CHECK(found == 3);
}

TEST_CASE("Валун выворотили: ямка с голым дном по его размеру, а дальше земля и трава прежние") {
    World w(7);
    const Vec3 p = meadow(w);
    for (const float r : {0.3F, 0.7F, 1.5F}) {
        World v(7);
        v.dent(p, r, 0.3F);
        CHECK(v.top(p.x, p.z) < p.y - 0.12F);
        CHECK(v.top(p.x, p.z) > p.y - 0.5F);
        CHECK(v.material(p.x, v.top(p.x, p.z) - 0.1F, p.z) != M_TURF);
        for (int i = 0; i < 16; ++i) {
            const float a = static_cast<float>(i) * 0.3927F, d = std::max(r, 0.45F) + 0.9F;
            const float x = p.x + std::cos(a) * d, z = p.z + std::sin(a) * d;
            CHECK(v.top(x, z) == doctest::Approx(w.top(x, z)));
            CHECK(v.material(x, v.top(x, z) - 0.1F, z) == w.material(x, w.top(x, z) - 0.1F, z));
        }
    }
}

TEST_CASE("Рыхлая ямка от пня: ни козырька, ни ровного круга, края пологие") {
    World w(7);
    w.set_soft(true);
    const Vec3 p = meadow(w);
    const auto cx = static_cast<std::int32_t>(std::floor(p.x / CHUNK)),
               cz = static_cast<std::int32_t>(std::floor(p.z / CHUNK));
    // Неподалёку может быть вход в пещеру со своими валиками: сравниваем с тем, что было до ямки.
    std::array<std::size_t, 9> was{};
    for (int k = 0; k < 9; ++k)
        was[static_cast<std::size_t>(k)] = w.rims(cx + k % 3 - 1, cz + k / 3 - 1).idx.size();
    w.dent(p, 0.7F, 0.32F);
    for (int k = 0; k < 9; ++k)
        CHECK(w.rims(cx + k % 3 - 1, cz + k / 3 - 1).idx.size() ==
              was[static_cast<std::size_t>(k)]);
    // Столбцы земли стоят через полметра: крутизна - между соседними.
    float steep = 0;
    for (int j = -4; j <= 4; ++j)
        for (int i = -4; i < 4; ++i) {
            const float a = static_cast<float>(i) * VOX, b = static_cast<float>(j) * VOX;
            steep = std::max(
                {steep, std::fabs(w.top(p.x + a + VOX, p.z + b) - w.top(p.x + a, p.z + b)) / VOX,
                 std::fabs(w.top(p.x + b, p.z + a + VOX) - w.top(p.x + b, p.z + a)) / VOX});
        }
    CHECK(steep < 0.85F);
}

TEST_CASE("Рыхлая ямка где угодно: валика нет ни у неё, ни на нетронутой круче поодаль") {
    // 441,8 478,2 - под дёрном глина; 82,5 -865 - в двадцати шагах скала; остальные - горные
    // склоны.
    struct Spot {
        std::uint32_t seed;
        float x, z, r;
    };
    for (const Spot q :
         {Spot{7, 441.83F, 478.25F, 0.7F}, Spot{7, -711.46F, 457.41F, 1.0F},
          Spot{7, -781.68F, 538.37F, 1.0F}, Spot{42, 82.52F, -865.06F, 0.7F},
          Spot{1001, -98.23F, 683.58F, 0.7F}, Spot{1001, -597.27F, -587.72F, 1.0F}}) {
        CAPTURE(q.seed);
        CAPTURE(q.x);
        World w(q.seed);
        w.set_soft(true);
        const auto cx = static_cast<std::int32_t>(std::floor(q.x / CHUNK)),
                   cz = static_cast<std::int32_t>(std::floor(q.z / CHUNK));
        w.dent({q.x, w.top(q.x, q.z), q.z}, q.r, 0.32F);
        for (int k = 0; k < 9; ++k)
            CHECK(w.rims(cx + k % 3 - 1, cz + k / 3 - 1).idx.empty());
    }
}

TEST_CASE("Вход в пещеру: дёрн держится до обрыва, а в новых мирах тонкой корки над сводом нет") {
    std::array<int, 2> thin{};
    for (int v = 0; v < 2; ++v) {
        World w(7, 6 + v);
        w.set_soft(true);
        int bald = 0;
        for (std::int32_t cz = -60; cz < -40; ++cz)
            for (std::int32_t cx = -20; cx < 10; ++cx) {
                const float x0 = static_cast<float>(cx) * CHUNK,
                            z0 = static_cast<float>(cz) * CHUNK;
                if (!w.gen().mouths(x0 - 1, z0 - 1, CHUNK + 4))
                    continue;
                std::vector<std::uint8_t> m;
                for (int k = 0; k < CN * CN; ++k) {
                    const int i = k % CN, j = k / CN;
                    const float x = x0 + static_cast<float>(i) * VOX,
                                z = z0 + static_cast<float>(j) * VOX, y = w.top(x, z);
                    const Column c = w.gen().column(x, z);
                    if (c.height < 4 || c.rock >= 0.2F || y < c.height - 0.3F ||
                        w.gen().density(x, y - 0.45F, z, c) >= 0)
                        continue;
                    ++thin[static_cast<std::size_t>(v)];
                    if (m.empty())
                        m = w.lawn(cx, cz);
                    const auto a = static_cast<std::size_t>(i * LAWN / CN),
                               b = static_cast<std::size_t>(j * LAWN / CN);
                    bald += w.material(x, y - 0.1F, z) == M_TURF && m[(b * LAWN + a) * 4] < 100;
                }
            }
        CHECK(bald * 50 <= thin[static_cast<std::size_t>(v)]);
    }
    CHECK(thin[0] > 50);
    CHECK(thin[1] * 5 < thin[0]);
}

TEST_CASE("Валик дёрна у входа в пещеру идёт ровно, без зубцов") {
    World w(7, 6);
    w.set_soft(true);
    int n = 0, teeth = 0;
    for (std::int32_t cz = -45; cz < -20; ++cz)
        for (std::int32_t cx = -20; cx < 10; ++cx) {
            const float x0 = static_cast<float>(cx) * CHUNK, z0 = static_cast<float>(cz) * CHUNK;
            if (!w.gen().mouths(x0 - 1, z0 - 1, CHUNK + 4))
                continue;
            const MeshData m = w.rims(cx, cz);
            // В сечении девять точек, пятая - бок валика: у соседних сечений она на одной высоте
            // над землёй.
            const auto over = [&](std::size_t v) {
                return m.pos[v * 3 + 1] - w.gen().height(x0 + m.pos[v * 3], z0 + m.pos[v * 3 + 2]);
            };
            for (std::size_t t = 0; t < m.idx.size(); ++t) {
                const auto a = static_cast<std::size_t>(m.idx[t]),
                           b = static_cast<std::size_t>(m.idx[t % 3 == 2 ? t - 2 : t + 1]);
                if (a % 9 != 4 || b % 9 != 4 || a >= b)
                    continue;
                ++n;
                teeth += std::fabs(over(a) - over(b)) > 0.05F ? 1 : 0;
            }
        }
    CHECK(n > 300);
    CHECK(teeth * 200 <= n);
}

namespace {
/// Земля, какой она нарисована: высота сетки перекопанных частей под точкой.
struct Drawn {
    std::vector<std::array<Vec3, 3>> tris;
    Drawn(const World& w, float px, float pz) {
        const auto part = [](float v) { return static_cast<std::int32_t>(std::floor(v / 8)); };
        const std::int32_t cy = part(w.gen().height(px, pz));
        for (int k = 0; k < 27; ++k) {
            const ChunkKey c{part(px) + k % 3 - 1, cy + k / 9 - 1, part(pz) + k / 3 % 3 - 1};
            const MeshData m = w.build_part(c);
            for (std::size_t i = 0; i < m.idx.size(); i += 3) {
                std::array<Vec3, 3> t;
                for (std::size_t j = 0; j < 3; ++j) {
                    const auto v = static_cast<std::size_t>(m.idx[i + j]) * 3;
                    t[j] = {m.pos[v] + static_cast<float>(c.x) * 8,
                            m.pos[v + 1] + static_cast<float>(c.y) * 8,
                            m.pos[v + 2] + static_cast<float>(c.z) * 8};
                }
                tris.push_back(t);
            }
        }
    }
    [[nodiscard]] float at(float x, float z, float from) const {
        float best = -1e3F;
        for (const auto& [a, b, c] : tris) {
            const float d = (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z);
            if (std::fabs(d) < 1e-7F)
                continue;
            const float u = ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d,
                        v = ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d;
            if (u < -1e-4F || v < -1e-4F || u + v > 1.0001F)
                continue;
            const float y = u * a.y + v * b.y + (1 - u - v) * c.y;
            if (y <= from && y > best)
                best = y;
        }
        return best;
    }
};
} // namespace

TEST_CASE("Валик дёрна лежит на земле, как бы ни копали: рядом, внахлёст, на склоне, ямки у ямы") {
    struct Spot {
        std::uint32_t seed;
        float x, z;
    };
    int sections = 0, hang = 0, gap = 0, steps = 0, folds = 0, jumps = 0;
    for (const Spot q : {Spot{7, 6.32F, 8.25F}, Spot{42, 18.06F, -17.94F}, Spot{7, -4.42F, 4.05F},
                         Spot{11, 20.67F, 90.82F}, Spot{11, 0.74F, -8.45F}})
        for (int form = 0; form < 3; ++form) {
            CAPTURE(q.seed);
            CAPTURE(q.x);
            World w(q.seed);
            w.set_soft(true);
            const auto hand = [&](float x, float z) {
                const float gx = (w.top(x + 0.25F, z) - w.top(x - 0.25F, z)) * 2,
                            gz = (w.top(x, z + 0.25F) - w.top(x, z - 0.25F)) * 2,
                            l = std::sqrt(1 + gx * gx + gz * gz);
                // Горсть побольше, если малая прошла между точками, - как у игрока.
                for (float r = 0.36F, got = 0; got <= 0.02F && r < 0.7F; r += 0.09F) {
                    const float in = r * 0.42F / l;
                    const EditResult e = w.dig({x + gx * in, w.top(x, z) - in, z + gz * in}, r,
                                               0.3F, l > 1.67F ? 1.0F : 1.15F);
                    for (const float v : e.removed)
                        got = std::max(got, v);
                }
            };
            for (int i = 0; i < 4; ++i)
                for (int j = 0; j < (form == 0 ? 1 : 3); ++j)
                    for (int k = 0; k < 4; ++k)
                        hand(q.x + static_cast<float>(i) * (form == 0 ? 1.1F : 0.45F),
                             q.z + static_cast<float>(j) * 0.45F);
            for (int k = 0; form == 2 && k < 2; ++k) {
                hand(q.x - 1.3F, q.z + 0.4F);
                hand(q.x + 0.6F, q.z + 2.1F);
                hand(q.x + 2.6F, q.z + 1);
            }
            const Drawn land(w, q.x + 1, q.z + 0.6F);
            const auto cx = static_cast<std::int32_t>(std::floor(q.x / CHUNK)),
                       cz = static_cast<std::int32_t>(std::floor(q.z / CHUNK));
            for (int k = 0; k < 9; ++k) {
                const std::int32_t rx = cx + k % 3 - 1, rz = cz + k / 3 - 1;
                const MeshData m = w.rims(rx, rz);
                // Соседние сечения: корни идут в ту же сторону, что и край, иначе дёрн смят.
                for (std::size_t t = 0; t < m.idx.size(); ++t) {
                    const auto a = static_cast<std::size_t>(m.idx[t]),
                               b = static_cast<std::size_t>(m.idx[t % 3 == 2 ? t - 2 : t + 1]);
                    if (a % 9 != 4 || b % 9 != 4 || a >= b)
                        continue;
                    const auto way = [&](std::size_t n, std::size_t e) {
                        return m.pos[(b - 4 + n) * 3 + e] - m.pos[(a - 4 + n) * 3 + e];
                    };
                    if (std::hypot(way(4, 0), way(4, 2)) < 0.06F)
                        continue; // сечения почти в одном месте: перехлёст в палец не виден
                    ++steps;
                    folds += way(0, 0) * way(4, 0) + way(0, 2) * way(4, 2) < 0 ? 1 : 0;
                    jumps += std::fabs(way(4, 1)) > 0.12F + 0.6F * std::hypot(way(4, 0), way(4, 2))
                                 ? 1
                                 : 0;
                }
                for (std::size_t v = 0; v + 26 < m.pos.size(); v += 27) {
                    const auto over = [&](std::size_t n, float up) {
                        const float x = m.pos[v + n * 3] + static_cast<float>(rx) * CHUNK,
                                    y = m.pos[v + n * 3 + 1],
                                    z = m.pos[v + n * 3 + 2] + static_cast<float>(rz) * CHUNK;
                        // У отвесной стенки земля в пяти сантиметрах может быть на метр выше:
                        // касается и её.
                        float g = land.at(x, z, y + up);
                        for (int e = 0; e < 4; ++e)
                            g = std::max(g, land.at(x + (e == 0   ? 0.05F
                                                         : e == 1 ? -0.05F
                                                                  : 0.0F),
                                                    z + (e == 2   ? 0.05F
                                                         : e == 3 ? -0.05F
                                                                  : 0.0F),
                                                    y + up));
                        return y - g;
                    };
                    if (std::hypot(m.pos[v] + static_cast<float>(rx) * CHUNK - q.x - 1,
                                   m.pos[v + 2] + static_cast<float>(rz) * CHUNK - q.z) > 5)
                        continue;
                    ++sections;
                    hang += std::max(over(0, 0.6F), over(1, 0.6F)) > 0.15F ? 1 : 0;
                    gap += over(8, 0.8F) > 0.04F ? 1 : 0;
                }
            }
        }
    CHECK(sections > 400);
    CHECK(hang * 200 <= sections); // было до метра с лишним под каждым пятнадцатым
    CHECK(gap * 50 <= sections);
    CHECK(steps > 400);
    CHECK(folds * 200 <= steps);
    CHECK(jumps * 200 <= steps);
}

TEST_CASE("Траншея на склоне: валик по всему краю, и просевшая земля его не накрывает") {
    World w(7, 7);
    w.set_soft(true);
    const Vec3 c{190.2625F, 7.294482F, 342.6838F};
    for (const float y : {-0.5F, -1.2F})
        for (int i = 0; i < 9; ++i)
            w.dig({c.x + static_cast<float>(i - 4) * 0.55F, c.y + y, c.z}, 0.75F, 0.6F, 1.0F);
    const Drawn land(w, c.x, c.z);
    const auto cx = static_cast<std::int32_t>(std::floor(c.x / CHUNK)),
               cz = static_cast<std::int32_t>(std::floor(c.z / CHUNK));
    int sections = 0, under = 0;
    for (int k = 0; k < 9; ++k) {
        const std::int32_t rx = cx + k % 3 - 1, rz = cz + k / 3 - 1;
        const MeshData m = w.rims(rx, rz);
        for (std::size_t v = 0; v + 26 < m.pos.size(); v += 27) {
            const float x = m.pos[v + 9] + static_cast<float>(rx) * CHUNK, y = m.pos[v + 10],
                        z = m.pos[v + 11] + static_cast<float>(rz) * CHUNK;
            if (std::hypot(x - c.x, z - c.z) > 4)
                continue;
            ++sections;
            under += land.at(x, z, y + 1) > y ? 1 : 0;
        }
    }
    CHECK(sections > 40);
    CHECK(under * 50 <= sections);
}

namespace {
struct Ring {
    int sections = 0, ends = 0, jumps = 0;
};
/// Край ямы в этом круге: сколько у него сечений, где он обрывается и где соседние сечения скачут.
/// Плитки сшиты: на их стыке одно и то же сечение есть у обеих.
Ring ring_of(const World& w, float px, float pz, float r) {
    struct Cut {
        float x, z, top, wide;
        int mates = 0;
    };
    std::vector<Cut> cuts;
    Ring out;
    const auto cx = static_cast<std::int32_t>(std::floor(px / CHUNK)),
               cz = static_cast<std::int32_t>(std::floor(pz / CHUNK));
    for (int k = 0; k < 9; ++k) {
        const std::int32_t rx = cx + k % 3 - 1, rz = cz + k / 3 - 1;
        const MeshData m = w.rims(rx, rz);
        std::vector<std::size_t> id;
        for (std::size_t v = 0; v + 26 < m.pos.size(); v += 27) {
            const Cut c{m.pos[v + 12] + static_cast<float>(rx) * CHUNK,
                        m.pos[v + 14] + static_cast<float>(rz) * CHUNK, m.pos[v + 7],
                        std::hypot(m.pos[v + 12] - m.pos[v + 6], m.pos[v + 14] - m.pos[v + 8])};
            std::size_t at = 0;
            while (at < cuts.size() && std::hypot(cuts[at].x - c.x, cuts[at].z - c.z) > 0.004F)
                ++at;
            if (at == cuts.size())
                cuts.push_back(c);
            id.push_back(at);
        }
        std::set<std::pair<std::size_t, std::size_t>> seen;
        for (std::size_t t = 0; t < m.idx.size(); ++t) {
            const auto a = static_cast<std::size_t>(m.idx[t]),
                       b = static_cast<std::size_t>(m.idx[t % 3 == 2 ? t - 2 : t + 1]);
            if (a % 9 != 4 || b % 9 != 4 || a == b ||
                !seen.insert({std::min(a / 9, b / 9), std::max(a / 9, b / 9)}).second)
                continue;
            Cut &p = cuts[id[a / 9]], &q = cuts[id[b / 9]];
            ++p.mates;
            ++q.mates;
            const float far = std::hypot(p.x - q.x, p.z - q.z);
            if (std::hypot(p.x - px, p.z - pz) < r)
                out.jumps += std::fabs(p.top - q.top) > 0.12F + 0.8F * far ||
                                     std::fabs(p.wide - q.wide) > 0.05F + 0.5F * far
                                 ? 1
                                 : 0;
        }
    }
    for (const Cut& c : cuts)
        if (std::hypot(c.x - px, c.z - pz) < r) {
            ++out.sections;
            out.ends += c.mates < 2 ? 1 : 0;
        }
    return out;
}
} // namespace

TEST_CASE("Горсть за горстью яма углубляется, где бы ни встал между точками земли: крошки с краёв её не держат") {
    for (int k = 0; k < 9; ++k) {
        World w(7, 7);
        w.set_soft(true);
        const float x = 75.71442F, z = 45.7617F, px = x + 0.17F * static_cast<float>(k % 3),
                    pz = z + 0.17F * static_cast<float>(k / 3);
        for (int i = 0; i < 5; ++i)
            (void)w.pour({x, w.top(x, z) + 0.1F, z}, 0.5F, M_DIRT);
        const float was = w.top(px, pz);
        int hits = 0;
        for (; hits < 40 && w.top(px, pz) > was - 1.2F; ++hits) {
            const float y = w.top(px, pz);
            EditResult e;
            for (float r = 0.3456F; e.cut <= 0.02F && e.blocked == 0 && r < 0.69F; r += 0.09F)
                e = w.dig({px, y - r * 0.42F, pz}, r, 0.2F, 1.15F);
        }
        CAPTURE(k);
        CAPTURE(was - w.top(px, pz));
        CHECK(hits < 40);
    }
}

TEST_CASE("Край ямы - замкнутое кольцо: и у выкопанной руками на стыке плиток, и у траншеи") {
    // Те же удары, что в прогоне dig до кадров d_edge: яма лежит поперёк границы плиток z = 32.
    World w(7, 7);
    w.set_soft(true);
    const float bx = 97.4525F, bz = 31.8326F;
    constexpr std::array<std::array<float, 2>, 9> HITS{{{0, 0},
                                                        {0.45F, 0},
                                                        {0.9F, 0.1F},
                                                        {0, 0.5F},
                                                        {0.5F, 0.5F},
                                                        {0.9F, 0.6F},
                                                        {2.3F, 0.4F},
                                                        {0.4F, 2},
                                                        {-1.1F, 0.6F}}};
    for (const auto& q : HITS)
        for (int k = 0; k < (q[0] < 1 && q[1] < 1 && q[0] > -1 ? 5 : 2); ++k) {
            const float x = bx + q[0], z = bz + q[1], y = w.top(x, z);
            for (float r = 0.36F, got = 0; got <= 0.02F && r < 0.68F; r += 0.09F)
                for (const float v : w.dig({x, y - r * 0.42F, z}, r, 0.3F, 1.15F).removed)
                    got = std::max(got, v);
        }
    const Ring hand = ring_of(w, bx + 0.45F, bz + 0.3F, 1.15F);
    CHECK(hand.sections > 20);
    CHECK(hand.ends == 0);
    CHECK(hand.jumps == 0);
    World v(7, 7);
    v.set_soft(true);
    for (const float y : {6.794482F, 6.094482F})
        for (int i = 0; i < 9; ++i)
            v.dig({190.2625F + static_cast<float>(i - 4) * 0.55F, y, 342.6838F}, 0.75F, 0.6F, 1.0F);
    const Ring trench = ring_of(v, 190.2625F, 342.6838F, 4);
    CHECK(trench.sections > 40);
    CHECK(trench.ends == 0);
    CHECK(trench.jumps == 0);
}

TEST_CASE("Карта дёрна: на лугу трава, на дороге её нет, у ямы край и свисающий валик") {
    World w(7);
    w.set_soft(true);
    const Vec3 p = meadow(w);
    const auto cx = static_cast<std::int32_t>(std::floor(p.x / CHUNK)),
               cz = static_cast<std::int32_t>(std::floor(p.z / CHUNK));
    const auto at = [&](const std::vector<std::uint8_t>& m, float x, float z) {
        const auto i = static_cast<std::size_t>((x / CHUNK - static_cast<float>(cx)) * LAWN),
                   j = static_cast<std::size_t>((z / CHUNK - static_cast<float>(cz)) * LAWN);
        return static_cast<int>(m[(j * LAWN + i) * 4]);
    };
    auto m = w.lawn(cx, cz);
    REQUIRE(m.size() == static_cast<std::size_t>(LAWN * LAWN * 4));
    CHECK(at(m, p.x, p.z) > 200);
    CHECK(w.rims(cx, cz).idx.empty());
    // Камней на полосе будущей дороги; на камень по 16 чисел, место - 3 и 11.
    const auto stones = [&] {
        int n = 0;
        for (int k = 0; k < 9; ++k) {
            const auto c = w.cobbles(cx + k % 3 - 1, cz + k / 3 - 1);
            for (std::size_t i = 0; i + 15 < c.size(); i += 16)
                n += std::fabs(c[i + 11] - p.z) < 0.8F && std::fabs(c[i + 3] - p.x) < 6 ? 1 : 0;
        }
        return n;
    };
    const int few = stones();
    w.set_roads(3, {p.x - 6, p.z, p.x + 6, p.z, 1.6F});
    CHECK(at(w.lawn(cx, cz), p.x, p.z) < 60);
    CHECK(stones() > few);
    w.set_roads(3, {});
    for (int i = 0; i < 4; ++i)
        w.dig({p.x, p.y - 0.25F * static_cast<float>(i), p.z}, 0.8F, 0.3F, 1.0F);
    m = w.lawn(cx, cz);
    CHECK(at(m, p.x, p.z) < 60);
    const MeshData lip = w.rims(cx, cz);
    REQUIRE(!lip.idx.empty());
    float low = 1e9F, high = -1e9F;
    for (std::size_t i = 1; i < lip.pos.size(); i += 3) {
        low = std::min(low, lip.pos[i]);
        high = std::max(high, lip.pos[i]);
    }
    CHECK(high < p.y + 0.6F);
    CHECK(low > p.y - 1.2F);
    // Насыпная земля лежит комьями.
    for (int i = 0; i < 12; ++i)
        w.pour({p.x, p.y + 0.6F, p.z}, 0.4F, M_DIRT);
    CHECK(!w.cobbles(cx, cz).empty());
}

TEST_CASE("Мягкий вид: в тундре снег лежит подушкой, а на горе под дёрном сразу камень") {
    World w(7);
    w.set_soft(true);
    const Generator& g = w.gen();
    int snow = 0, bare = 0;
    for (int i = 0; i < 6000 && (snow == 0 || bare == 0); ++i) {
        const float a = static_cast<float>(i) * 2.4F, r = std::sqrt(static_cast<float>(i)) * 38;
        const float x = std::cos(a) * r, z = std::sin(a) * r;
        const Column c = g.column(x, z);
        const ChunkKey k{static_cast<std::int32_t>(std::floor(x / CHUNK)),
                         static_cast<std::int32_t>(std::floor(c.height / CHUNK)),
                         static_cast<std::int32_t>(std::floor(z / CHUNK))};
        if (snow == 0 && c.temp < -0.5F && c.rock < 0.05F && c.height > 6 && c.height < 40) {
            const MeshData m = w.build_chunk(k);
            for (std::size_t v = 0; v * 2 < m.uv.size(); ++v)
                snow += m.uv[v * 2] > 0.95F && m.uv2[v * 2 + 1] < -0.95F ? 1 : 0;
            CHECK(snow > 0);
        }
        if (bare == 0 && c.rock > 0.9F && c.temp > 0 && c.lava < -900) {
            const MeshData m = w.build_chunk(k);
            int soil = 0;
            for (std::size_t v = 0; v * 2 < m.uv.size(); ++v) {
                const bool grass = m.uv[v * 2] > 0.5F, rock = m.uv[v * 2 + 1] > 0.5F;
                bare += rock ? 1 : 0;
                soil += !grass && !rock && m.uv2[v * 2] < 0.5F ? 1 : 0;
            }
            CHECK(bare > 0);
            CHECK(soil * 20 < bare);
            // Копнули голую скалу - дёрну свисать неоткуда.
            w.dig({x, c.height, z}, 1.2F, 1.0F, 1.0F);
            CHECK(w.rims(k.x, k.z).idx.empty());
        }
    }
    CHECK(snow > 0);
    CHECK(bare > 0);
}

TEST_CASE("Мелкая сетка земли: та же поверхность, площадь цела, камень мельче прочего") {
    MeshData m;
    // Плита 2 на 2 м: левая половина - камень, правая - трава.
    for (int x = 0; x <= 2; ++x)
        for (int z = 0; z <= 1; ++z) {
            m.pos.insert(m.pos.end(), {static_cast<float>(x), 1.0F, static_cast<float>(z) * 2});
            m.nrm.insert(m.nrm.end(), {0, 1, 0});
            m.col.insert(m.col.end(), {0.5F, 0.5F, 0.5F, 0});
            m.uv.insert(m.uv.end(), {x == 2 ? 1.0F : 0.0F, x == 0 ? 1.0F : 0.0F});
            m.uv2.insert(m.uv2.end(), {0, 0});
            m.turf.insert(m.turf.end(), {128, 128, 128, 255});
        }
    m.idx = {0, 1, 2, 2, 1, 3, 2, 3, 4, 4, 3, 5};
    const auto cells = ground_cells(m, 4);
    REQUIRE(cells.size() == 1);
    // Камень с травой рядом - это «прочее»: у лёгких шейдеров границ пород нет.
    CHECK(covers(m, 0)[0] == Cover::rest);
    CHECK(cells[0] == ChunkKey{0, 0, 0});
    const MeshData fine = relief(m, {0, 0, 0}, {4, 4, 4}, {4, 0, 0}).mesh;
    CHECK(fine.idx.size() == 2 * 16 * 3); // два каменистых треугольника, каждый на 16
    CHECK(fine.pos.size() == 25 * 3); // общее ребро у двух треугольников одно
    CHECK(fine.uv.size() == 25 * 2);
    CHECK(fine.turf.size() == 25 * 4);
    auto covered = [](const MeshData& d) {
        float area = 0;
        for (std::size_t t = 0; t < d.idx.size(); t += 3) {
            auto p = [&](std::size_t k) {
                const auto v = static_cast<std::size_t>(d.idx[t + k]) * 3;
                return Vec3{d.pos[v], d.pos[v + 1], d.pos[v + 2]};
            };
            const Vec3 a = p(0), b = p(1), c = p(2);
            // Обход тот же, что у исходной сетки: знак площади у всех один.
            const float s = ((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) / 2;
            CHECK(s < 0);
            area -= s;
        }
        return area;
    };
    CHECK(covered(fine) == doctest::Approx(2.0F));
    CHECK(relief(m, {4, 0, 0}, {8, 4, 4}, {4, 3, 8}).mesh.idx.empty());
    // Земля рядом режется реже камня, а общее ребро делит, как он: закрыто всё, без щелей и нахлёста.
    const MeshData both = relief(m, {0, 0, 0}, {4, 4, 4}, {4, 3, 8}).mesh;
    CHECK(covered(both) == doctest::Approx(4.0F));
    CHECK(both.idx.size() > 2 * 16 * 3);
    CHECK(both.idx.size() <= (2 * 16 + 2 * 12) * 3);
}

TEST_CASE("Земля делится по видам, а бугры мелкой сетки лежат в пределах") {
    MeshData m;
    // Полоса в 12 м вдоль x: трава, дальше песок, дальше скала.
    for (int x = 0; x <= 24; ++x)
        for (int z = 0; z <= 1; ++z) {
            m.pos.insert(m.pos.end(), {static_cast<float>(x) / 2, 1.0F, static_cast<float>(z)});
            m.nrm.insert(m.nrm.end(), {0, 1, 0});
            m.col.insert(m.col.end(), {0.5F, 0.5F, 0.5F, 0});
            m.uv.insert(m.uv.end(), {x < 9 ? 1.0F : 0.0F, x > 16 ? 1.0F : 0.0F});
            m.uv2.insert(m.uv2.end(), {x >= 9 && x <= 16 ? 1.0F : 0.0F, 0});
            m.turf.insert(m.turf.end(), {128, 128, 128, 255});
            if (x < 24 && z == 0) {
                const int a = x * 2;
                m.idx.insert(m.idx.end(), {a, a + 1, a + 2, a + 2, a + 1, a + 3});
            }
        }
    const auto is = covers(m, 1);
    CHECK(is[0] == Cover::turf);
    CHECK(is[16] == Cover::edge); // между травой и песком
    CHECK(is[24] == Cover::bare);
    CHECK(is[32] == Cover::rest); // между песком и скалой
    CHECK(is[46] == Cover::rock);
    // Карта высот: половина щелей, половина макушек.
    std::vector<std::uint8_t> h(64 * 64);
    for (std::size_t i = 0; i < h.size(); ++i)
        h[i] = i / 32 % 2 == 0 ? 25 : 255;
    const Relief got = relief(m, {0, 0, 0}, {12, 2, 2}, {4, 3, 0}, {}, {}, Lumps(h, 64));
    int lo = 255, hi = 0;
    for (std::size_t v = 1; v < got.made.size(); v += 4) {
        lo = std::min<int>(lo, got.made[v]);
        hi = std::max<int>(hi, got.made[v]);
    }
    CHECK(lo > 60); // щель не глубже, чем опущена земля под сеткой: 0,165 м
    CHECK(lo < 90);
    CHECK(hi > 140);
    CHECK(hi < 170);
}

TEST_CASE("У стены дома земля поднимается валиком и заворачивается вниз") {
    MeshData m;
    // Ровная плита 6 на 6 м на высоте метра, шаг полметра.
    const int n = 13;
    for (int z = 0; z < n; ++z)
        for (int x = 0; x < n; ++x) {
            const float fx = static_cast<float>(x) / 2, fz = static_cast<float>(z) / 2;
            m.pos.insert(m.pos.end(), {fx, 1.0F, fz});
            m.nrm.insert(m.nrm.end(), {0, 1, 0});
            m.col.insert(m.col.end(), {0.5F, 0.5F, 0.5F, 0});
            m.uv.insert(m.uv.end(), {1, 0});
            m.uv2.insert(m.uv2.end(), {0, 0});
            m.turf.insert(m.turf.end(), {128, 128, 128, 255});
            if (x + 1 < n && z + 1 < n) {
                const int a = z * n + x;
                m.idx.insert(m.idx.end(), {a, a + 1, a + n, a + n, a + 1, a + n + 1});
            }
        }
    // Дом занимает x < 2, верх подошвы на 40 см выше земли.
    const std::vector<Wall> walls{{0, 3, 1, 0, 2, 5, 1.4F, 0.2F}};
    const Relief got = relief(m, {0, 0, 0}, {6, 6, 6}, {0, 0, 8}, {}, walls);
    REQUIRE(!got.mesh.idx.empty());
    REQUIRE(got.made.size() == got.mesh.pos.size() / 3 * 4);
    float top = 0, seam = 0, away = 0;
    int dark = 0;
    for (std::size_t v = 0; v < got.mesh.pos.size() / 3; ++v) {
        const float x = got.mesh.pos[v * 3], y = got.mesh.pos[v * 3 + 1] - 1;
        CHECK(y > -0.001F);
        CHECK(y < 0.31F); // камни подошвы видны
        if (x > 2.35F && x < 2.55F)
            top = std::max(top, y);
        if (x > 1.9F && x < 2.03F)
            seam = std::max(seam, y);
        if (x > 3.6F)
            away = std::max(away, y);
        // Складка темна у самой стены, а к краю сетки под домом сходит на нет: иначе у дома,
        // которого не видно, край читался чёрными зубцами.
        const int fold = got.made[v * 4];
        if (x < 1.80F)
            CHECK(fold < 20);
        if (x > 2.03F && x < 2.09F)
            dark = std::max(dark, fold);
    }
    CHECK(dark > 200);
    CHECK(top > 0.09F);
    CHECK(seam < 0.01F);
    CHECK(away < 0.01F);
    // Вершины общих рёбер не повторяются, а для дали есть та же сетка пореже.
    CHECK(got.mesh.idx.size() > got.mesh.pos.size() / 3 * 5);
    CHECK(got.half.size() * 3 < got.mesh.idx.size());
    CHECK(got.rare.size() < got.half.size());
    // Край у всех ступеней один и тот же: соседняя клетка редеет в свой миг, и между ними не должно быть щели.
    const auto rim_of = [](const std::vector<std::int32_t>& idx) {
        std::map<std::pair<std::int32_t, std::int32_t>, int> n;
        for (std::size_t i = 0; i < idx.size(); i += 3)
            for (std::size_t k = 0; k < 3; ++k)
                ++n[std::minmax(idx[i + k], idx[i + (k + 1) % 3])];
        std::erase_if(n, [](const auto& e) { return e.second > 1; });
        return n;
    };
    const auto full = rim_of(got.mesh.idx);
    const auto thinner = [&](const std::vector<std::int32_t>& idx) {
        const auto open = rim_of(idx);
        return std::all_of(full.begin(), full.end(),
                           [&](const auto& e) { return open.contains(e.first); });
    };
    CHECK(thinner(got.half));
    CHECK(thinner(got.rare));
    // И лежит редкая сетка ровно там же, где частая: без дыр, нахлёстов и вывернутых кусков.
    const auto spread = [&](const std::vector<std::int32_t>& idx) {
        float sum = 0, least = 0;
        const auto& p = got.mesh.pos;
        for (std::size_t i = 0; i < idx.size(); i += 3) {
            const auto a = static_cast<std::size_t>(idx[i]) * 3,
                       b = static_cast<std::size_t>(idx[i + 1]) * 3,
                       c = static_cast<std::size_t>(idx[i + 2]) * 3;
            const float s = (p[b] - p[a]) * (p[c + 2] - p[a + 2]) -
                            (p[c] - p[a]) * (p[b + 2] - p[a + 2]);
            sum += s;
            least = std::min(least, s);
        }
        return std::pair{sum, least};
    };
    const auto whole = spread(got.mesh.idx);
    for (const auto* idx : {&got.half, &got.rare}) {
        CHECK(spread(*idx).first == doctest::Approx(whole.first).epsilon(0.001));
        CHECK(spread(*idx).second >= whole.second - 1e-5F);
    }
    // У ствола валик кругом и меньше.
    const std::vector<Wall> trunk{{4, 3, 1, 0, 0, 0, 2.0F, 0.9F, 0.4F, 0.6F}};
    const Relief ring = relief(m, {0, 0, 0}, {6, 6, 6}, {0, 0, 8}, {}, trunk);
    for (int side = 0; side < 4; ++side) {
        float crest = 0;
        for (std::size_t v = 0; v < ring.mesh.pos.size() / 3; ++v) {
            const float x = ring.mesh.pos[v * 3] - 4, z = ring.mesh.pos[v * 3 + 2] - 3;
            const float r = std::sqrt(x * x + z * z), y = ring.mesh.pos[v * 3 + 1] - 1;
            const float to = side == 0 ? x : side == 1 ? -x : side == 2 ? z : -z;
            if (r > 0.55F && r < 0.8F && to > 0.5F)
                crest = std::max(crest, y);
            if (r < 0.4F || r > 1.3F)
                CHECK(y < 0.001F);
        }
        CHECK(crest > 0.05F);
        CHECK(crest < 0.17F);
    }
    // Подошва вровень с землёй: насыпать некуда.
    const std::vector<Wall> low{{0, 3, 1, 0, 2, 5, 1.05F, 0.2F}};
    for (std::size_t v = 0;
         const float q : relief(m, {0, 0, 0}, {6, 6, 6}, {0, 0, 8}, {}, low).mesh.pos)
        if (v++ % 3 == 1)
            CHECK(q == doctest::Approx(1.0F));
}

TEST_CASE("Берег реки у шестой версии уходит под воду полого, а стрежень глубок") {
    float was = 0, now = 0;
    int n = 0;
    for (const std::uint32_t seed : {7U, 11U, 23U}) {
        const Generator old(seed, 5), gen(seed, 6);
        for (int i = 0; i < 90; ++i) {
            // Идём поперёк реки от берега к стрежню и смотрим самый крутой шаг.
            const float z = static_cast<float>(i) * 14.0F - 600.0F;
            const auto steepest = [&](const Generator& g) {
                float best = -1, deep = 0, prev = g.column(-400, z).height;
                for (float x = -399; x < 400; x += 1) {
                    const float h = g.column(x, z).height;
                    if (g.column(x, z).river > 0.2F && h < 0 && prev < 0 && h > -2.5F)
                        best = std::max(best, std::fabs(h - prev));
                    deep = std::min(deep, h);
                    prev = h;
                }
                return std::pair{best, deep};
            };
            const auto [a, da] = steepest(old);
            const auto [b, db] = steepest(gen);
            if (a < 0 || b < 0 || da > -2.5F)
                continue;
            was += a;
            now += b;
            CHECK(db < -2.4F);
            ++n;
        }
    }
    REQUIRE(n > 20);
    MESSAGE("круче всего, м на метр: было " << was / static_cast<float>(n) << ", стало "
                                            << now / static_cast<float>(n));
    CHECK(now < was * 0.7F);
}

TEST_CASE("Пустота у самой травы: вход в пещеру, тонкий свод и яма, а под цельной землёй её нет") {
    World w(7, 6);
    int natural = 0, open = 0;
    for (float x = -400; x < 400; x += 7)
        for (float z = -400; z < 400; z += 7) {
            const bool empty = w.hollow(x, z, 2.5F);
            natural += empty ? 1 : 0;
            if (w.gen().height(x, z) > 4 && w.top(x, z) < w.gen().height(x, z) - 3 &&
                w.gen().column(x, z).rock < 0.1F) {
                ++open;
                CHECK(empty);
            }
        }
    CHECK(natural >= open);
    CHECK(open > 0);
    float x = 0;
    while (w.gen().height(x, 5) < 6 || w.hollow(x, 5, 2.5F))
        x += 3;
    const float y = w.top(x, 5);
    for (int i = 0; i < 5; ++i)
        w.dig({x, y - 0.5F * static_cast<float>(i), 5}, 1.0F, 1.0F, 0.0F);
    CHECK(w.hollow(x, 5, 2.5F));
}

TEST_CASE("Кто меняет землю, не ждёт, пока её читают без остановки") {
    World w(7, 6);
    std::atomic<bool> stop{false};
    std::vector<std::thread> readers;
    for (int i = 0; i < 4; ++i)
        readers.emplace_back([&w, &stop, i] {
            float x = static_cast<float>(i) * 500;
            while (!stop.load())
                (void)w.top(x += 0.7F, 30.0F);
        });
    const auto from = std::chrono::steady_clock::now();
    for (int i = 0; i < 60; ++i) {
        const float x = static_cast<float>(i) * 2;
        w.paint({x, w.top(x, 5), 5}, 1.4F, M_MUD);
    }
    const std::chrono::duration<double> took = std::chrono::steady_clock::now() - from;
    stop = true;
    for (std::thread& t : readers)
        t.join();
    CHECK(took.count() < 5.0);
}

TEST_CASE("Повторный вопрос о земле и воде даёт то же, что и первый, и после правки тоже") {
    World w(7);
    const Generator& g = w.gen();
    const auto same = [&](const World& a, const World& b) {
        int bad = 0;
        for (int turn = 0; turn < 3; ++turn) // второй и третий раз отвечает память
            for (int i = 0; i < 400; ++i) {
                const float x = static_cast<float>(i % 20) * 0.31F - 3,
                            z = static_cast<float>(i / 20) * 0.37F - 3;
                const float y = g.height(x, z);
                bad += a.top(x, z) == b.top(x, z) ? 0 : 1;
                bad += a.surface(x, z, y + 2) == b.surface(x, z, y + 2) ? 0 : 1;
                bad += a.surface(x, z, y - 1) == b.surface(x, z, y - 1) ? 0 : 1;
                bad += a.density(x, y + 0.5F, z) == b.density(x, y + 0.5F, z) ? 0 : 1;
                bad += a.water_level(x, z) == b.water_level(x, z) ? 0 : 1;
                bad += a.height(x, z) == y ? 0 : 1;
            }
        return bad;
    };
    World other(7);
    CHECK(same(w, other) == 0);
    // Одинаковые правки в двух мирах: первый перед этим уже всё спрашивал, второй - ещё нет.
    World late(7);
    for (World* q : {&w, &late}) {
        const float y = g.height(0, 0);
        (void)q->dig({0, y, 0}, 1.6F, 1.0F, 1.0F);
        (void)q->pour({2, g.height(2, 1), 1}, 1.5F, M_DIRT);
        (void)q->flood(0, 0, 3);
    }
    CHECK(same(w, late) == 0);
    CHECK(w.top(0, 0) < g.height(0, 0) - 0.5F);
    // Другой мир на том же месте в памяти старых ответов не получает.
    const World sea(8);
    CHECK(sea.height(3, 4) == Generator(8).height(3, 4));
}
