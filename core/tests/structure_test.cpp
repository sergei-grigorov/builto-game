#include "builto/hull.hpp"

#include <doctest/doctest.h>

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
