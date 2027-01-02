#include "builto/hull.hpp"

#include <doctest/doctest.h>

#include <algorithm>

using namespace builto;

namespace {
Part box(float x, float y, float z, float hx, float hy, float hz, float mass, bool ground = false) {
    Part p;
    p.pos = {x, y, z};
    p.ax[0] = {1, 0, 0};
    p.ax[1] = {0, 1, 0};
    p.ax[2] = {0, 0, 1};
    p.half = {hx, hy, hz};
    p.mass = mass;
    p.bend = 400;
    p.crush = 4000;
    p.joint = 0;
    p.grounded = ground;
    return p;
}
} // namespace

TEST_CASE("Балка на двух стойках стоит, без одной падает") {
    Structure s;
    s.add(1, box(-2, 1, 0, 0.1F, 1, 0.1F, 30, true));
    s.add(2, box(2, 1, 0, 0.1F, 1, 0.1F, 30, true));
    s.add(3, box(0, 2.1F, 0, 2.2F, 0.1F, 0.1F, 40));
    CHECK(s.solve({3}).fall.empty());
    s.remove(1);
    const Verdict v = s.solve({3});
    REQUIRE(v.fall.size() == 1);
    CHECK(v.fall[0] == 3);
}

TEST_CASE("Длинный пролёт ломается под грузом, а с подпоркой держит") {
    Structure s;
    s.add(1, box(-3, 1, 0, 0.1F, 1, 0.1F, 30, true));
    s.add(2, box(3, 1, 0, 0.1F, 1, 0.1F, 30, true));
    Part beam = box(0, 2.1F, 0, 3.2F, 0.1F, 0.1F, 40);
    beam.extra = 120;
    s.add(3, beam);
    CHECK(s.solve({3}).crack.size() == 1);
    s.add(4, box(0, 1, 0, 0.1F, 1, 0.1F, 30, true));
    CHECK(s.solve({3}).crack.empty());
}

TEST_CASE("Кирпичная стена стоит, выбитый низ роняет столб сверху") {
    Structure s;
    int id = 1;
    for (int row = 0; row < 10; ++row)
        for (int i = 0; i < 6; ++i) {
            Part p =
                box(static_cast<float>(i) * 0.41F + (row % 2 ? 0.2F : 0),
                    0.1F + static_cast<float>(row) * 0.205F, 0, 0.2F, 0.1F, 0.1F, 25, row == 0);
            p.joint = 40;
            s.add(id++, p);
        }
    CHECK(s.solve({1}).fall.empty());
    CHECK(s.solve({1}).crack.empty());
    for (int i = 1; i <= 6; ++i)
        s.remove(i);
    CHECK(s.solve({7}).fall.size() == 54);
}

TEST_CASE("Корыто сухое до борта, с дырой - нет") {
    std::vector<Part> p;
    p.push_back(box(0, 0, 0, 2, 0.03F, 1, 10));
    p.push_back(box(-2, 0.5F, 0, 0.03F, 0.5F, 1, 10));
    p.push_back(box(2, 0.5F, 0, 0.03F, 0.5F, 1, 10));
    p.push_back(box(0, 0.5F, -1, 2, 0.5F, 0.03F, 10));
    const Hull open = scan_hull(p, 0.25F);
    p.push_back(box(0, 0.5F, 1, 2, 0.5F, 0.03F, 10));
    const Hull shut = scan_hull(p, 0.25F);
    CHECK(open.volume < 0.2F);
    CHECK(shut.volume > 3.5F);
}

TEST_CASE("Лестница из плит, нависшая вбок, опрокидывается целиком") {
    // Каждая плита по отдельности лежит на нижней, но середина веса всех вместе - уже в воздухе.
    auto stack = [](float shift) {
        Structure s;
        for (int i = 0; i < 9; ++i)
            s.add(i + 1, box(static_cast<float>(i) * shift, 0.1F + static_cast<float>(i) * 0.2F, 0,
                             0.5F, 0.1F, 0.3F, 60, i == 0));
        return s.solve({1}).fall.size();
    };
    CHECK(stack(0.05F) == 0);
    CHECK(stack(0.30F) >= 5);
}

TEST_CASE("Подрубленная стена держится до поры") {
    Structure s;
    int id = 1;
    for (int row = 0; row < 8; ++row)
        for (int i = 0; i < 8; ++i) {
            Part p = box(static_cast<float>(i) * 0.5F, 0.16F + static_cast<float>(row) * 0.3F, 0,
                         0.24F, 0.16F, 0.16F, 27, row == 0);
            p.press = 700;
            p.joint = 130;
            s.add(id++, p);
        }
    CHECK(s.solve({1}).crack.empty());
    s.remove(10);
    CHECK(s.solve({20}).crack.empty());
    for (const int i : {11, 12, 13, 14, 15})
        s.remove(i);
    const Verdict v = s.solve({20});
    CHECK(v.crack.size() + v.fall.size() > 0);
}

TEST_CASE("Огромная постройка не падает по краю расчёта") {
    // Считаем не больше шести тысяч деталей: что держит дальние, мы не видим, и ронять их нельзя.
    Structure s;
    int id = 1;
    for (int row = 0; row < 90; ++row)
        for (int i = 0; i < 100; ++i) {
            Part p = box(static_cast<float>(i) * 0.5F, 0.16F + static_cast<float>(row) * 0.3F, 0,
                         0.24F, 0.16F, 0.16F, 27, row == 0);
            p.crush = 1e6F;
            s.add(id++, p);
        }
    CHECK(s.solve({89 * 100 + 50}).fall.empty());
}

TEST_CASE("Бревно не висит на том, что лежит на нём сверху") {
    // Простенок между проёмами: четыре коротких бревна, верхнее держит перемычка.
    auto pier = [](bool laid) {
        Structure s;
        for (int row = 0; row < 4; ++row) {
            Part p =
                box(0, 0.15F + static_cast<float>(row) * 0.3F, 0, 0.6F, 0.15F, 0.15F, 50, row == 0);
            p.joint = 390;
            s.add(row + 1, p);
        }
        Part top = box(0, 1.35F, 0, 3, 0.15F, 0.15F, 240);
        top.joint = 390;
        top.bend = 4000;
        s.add(5, top);
        s.add(6, box(-2.9F, 0.6F, 0, 0.1F, 0.6F, 0.1F, 30, true));
        s.add(7, box(2.9F, 0.6F, 0, 0.1F, 0.6F, 0.1F, 30, true));
        if (laid)
            for (int i = 1; i <= 5; ++i)
                s.set_loose(i, LAID);
        s.remove(2);
        return s.solve({1, 3}).fall;
    };
    CHECK(pier(false).empty());
    const auto fall = pier(true);
    CHECK(fall.size() == 2);
    CHECK(std::find(fall.begin(), fall.end(), 5) == fall.end());
}

TEST_CASE("Перерубленное с двух сторон скатывается с бревна, а поперечина его держит") {
    Structure s;
    s.add(1, box(0, 0.15F, 0, 2, 0.15F, 0.15F, 200, true));
    Part mid = box(0, 0.45F, 0, 0.5F, 0.15F, 0.15F, 50);
    mid.joint = 80;
    s.add(2, mid);
    CHECK(s.solve({2}).fall.empty());
    s.set_loose(2, LAID | SEVERED | STUB);
    CHECK(s.solve({2}).fall.size() == 1);
    s.add(3, box(0, 0.25F, 0, 0.15F, 0.1F, 2, 200, true));
    CHECK(s.solve({2}).fall.empty());
}

TEST_CASE("Обрубок балки держится на одном конце, только пока короткий") {
    auto stub = [](float half) {
        Structure s;
        Part wall = box(0, 2, 0, 0.1F, 0.3F, 0.5F, 300, true);
        wall.joint = 390;
        s.add(1, wall);
        Part p = box(0.05F + half, 2, 0, half, 0.08F, 0.08F, half * 27);
        p.joint = half * 40;
        s.add(2, p);
        s.set_loose(2, SEVERED);
        return s.solve({2}).fall.size();
    };
    CHECK(stub(0.12F) == 0);
    CHECK(stub(0.9F) == 1);
}

TEST_CASE("Дом, влитый целиком, держится так же, как поставленный по детали") {
    std::vector<Part> house;
    for (int y = 0; y < 6; ++y)
        for (int x = 0; x < 9; ++x)
            house.push_back(box(static_cast<float>(x) * 0.5F + (y % 2 != 0 ? 0.25F : 0.0F),
                                0.15F + static_cast<float>(y) * 0.3F, 0, 0.25F, 0.15F, 0.15F, 20,
                                y == 0));
    house.push_back(box(2, 1.9F, 1.5F, 0.1F, 0.1F, 1.6F, 30));
    // Чужое по соседству: столб под концом балки и доска поверх стены.
    const Part post = box(2, 0.9F, 3.0F, 0.1F, 0.9F, 0.1F, 40, true);
    const Part lid = box(1, 1.9F, 0, 0.4F, 0.1F, 0.2F, 8);
    Structure one, two, kit;
    std::vector<std::int32_t> ids;
    for (Structure* s : {&one, &two}) {
        s->add(1, post);
        s->add(2, lid);
    }
    for (std::size_t i = 0; i < house.size(); ++i) {
        kit.add(static_cast<std::int32_t>(i), house[i]);
        // Одну деталь успели выбить, пока дом раскладывали.
        ids.push_back(i == 13 ? -1 : 100 + static_cast<std::int32_t>(i) * 3);
        if (i != 13)
            one.add(ids.back(), house[i]);
    }
    two.join(std::move(kit), ids);
    const auto sorted = [](std::vector<std::int32_t> v) {
        std::sort(v.begin(), v.end());
        return v;
    };
    const auto same = [&] {
        CHECK(sorted(one.near({2, 1, 1}, 20)) == sorted(two.near({2, 1, 1}, 20)));
        for (const auto id : one.near({2, 1, 1}, 20))
            CHECK(sorted(one.neighbors(id)) == sorted(two.neighbors(id)));
        const std::vector<std::int32_t> seeds{2, ids[20], ids.back()};
        const Verdict a = one.solve(seeds), b = two.solve(seeds);
        CHECK(sorted(a.fall) == sorted(b.fall));
        CHECK(sorted(a.crack) == sorted(b.crack));
    };
    same();
    CHECK(two.neighbors(1) == std::vector<std::int32_t>{ids.back()});
    CHECK(!two.neighbors(2).empty());
    // Потом его ломают, как любой другой.
    for (const std::size_t i : {0U, 1U, 2U, 3U, 30U}) {
        one.remove(ids[i]);
        two.remove(ids[i]);
        same();
    }
}

TEST_CASE("Балка, врубленная торцом в поперечину, пролётом считается до неё") {
    Structure s;
    s.add(1, box(-3, 1, 0, 0.1F, 1, 0.5F, 300, true));
    Part head = box(3.1F, 2.1F, 0, 0.1F, 0.1F, 1, 40, true);
    head.joint = 900;
    s.add(2, head);
    Part beam = box(0, 2.1F, 0, 3.0F, 0.1F, 0.1F, 40);
    beam.joint = 900;
    beam.extra = 40;
    beam.bend = 500;
    s.add(3, beam);
    CHECK(s.solve({3}).crack.empty());
    s.remove(2);
    CHECK(!s.solve({3}).crack.empty() + !s.solve({3}).fall.empty() > 0);
}

TEST_CASE("Дом, влитый в улицу, связан с соседями так же, как поставленный по детали") {
    const auto house = [](float x) {
        std::vector<Part> out;
        for (int y = 0; y < 6; ++y)
            for (int i = 0; i < 6; ++i)
                out.push_back(box(x + static_cast<float>(i), 0.25F + static_cast<float>(y) * 0.5F,
                                  0, 0.5F, 0.25F, 0.2F, 20, y == 0));
        return out;
    };
    Structure whole, apart;
    int id = 0;
    for (const float x : {-6.0F, 6.0F, 40.0F})
        for (const Part& p : house(x)) {
            whole.add(id, p);
            apart.add(id++, p);
        }
    Structure one;
    std::vector<std::int32_t> ids;
    for (const Part& p : house(0)) {
        one.add(static_cast<std::int32_t>(ids.size()), p);
        apart.add(id, p);
        ids.push_back(id++);
    }
    whole.join(std::move(one), ids);
    for (int i = 0; i < id; ++i) {
        auto a = whole.neighbors(i), b = apart.neighbors(i);
        std::sort(a.begin(), a.end());
        std::sort(b.begin(), b.end());
        CHECK(a == b);
    }
    CHECK(whole.list().size() == static_cast<std::size_t>(id));
}

TEST_CASE("Расчёт накоротке видит то, что сломалось рядом") {
    Structure s;
    for (int i = 0; i < 40; ++i)
        s.add(i, box(0, 0.5F + static_cast<float>(i), 0, 0.5F, 0.5F, 0.5F, 1, i == 0));
    s.add(100, box(0.95F, 39.5F, 0, 0.5F, 0.4F, 0.4F, 50));
    CHECK(s.solve({100}, 5).fall == s.solve({100}).fall);
    CHECK(s.solve({100}, 5).fall.size() == 1);
}

TEST_CASE("Прибитый настил держится над рекой, только пока до опоры недалеко") {
    // Доски встык, как мост: 2 м вдоль, 2,2 м поперёк, на обоих берегах лежат на земле.
    const auto deck = [](int n, int pile) {
        Structure s;
        for (int i = 0; i < n; ++i) {
            Part p = box(static_cast<float>(i) * 2.0F, 2.0F, 0, 1.03F, 0.05F, 1.1F, 235,
                         i == 0 || i == n - 1);
            p.bend = 5720;
            p.joint = 520;
            s.add(i, p);
            if (pile > 0 && i % pile == 0)
                s.add(100 + i, box(static_cast<float>(i) * 2.0F, 0.97F, 0, 0.13F, 0.97F, 0.13F, 70, true));
        }
        std::vector<std::int32_t> all;
        for (int i = 0; i < n; ++i)
            all.push_back(i);
        return s.solve(all);
    };
    const Verdict far = deck(15, 0);
    CHECK(!far.crack.empty());
    CHECK(std::ranges::find(far.crack, 7) != far.crack.end()); // середина
    CHECK(std::ranges::find(far.crack, 1) == far.crack.end()); // у берега держится
    CHECK(deck(3, 0).crack.empty());
    const Verdict stood = deck(15, 1);
    CHECK(stood.crack.empty());
    CHECK(stood.fall.empty());
}

TEST_CASE("Шпангоут выше своей ширины стоит на киле, а без киля падает") {
    // Носовой шпангоут торгового судна: 395 кг, высотой 7,45 м. Плечо до киля считали по высоте, и
    // он срывался, хотя соседние, что шире себя, стояли.
    Structure s;
    Part keel = box(0, 0, 0, 17, 0.15F, 0.15F, 900, true);
    keel.joint = 10800;
    s.add(1, keel);
    Part rib = box(15.35F, 3.87F, 0, 0.085F, 3.725F, 3.72F, 395);
    rib.joint = 4740;
    s.add(2, rib);
    CHECK(s.solve({2}).fall.size() == 1);
    s.set_loose(2, HEEL);
    CHECK(s.solve({2}).fall.empty());
    s.remove(1);
    CHECK(s.solve({2}).fall.size() == 1);
}
