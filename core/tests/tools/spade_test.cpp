#include "builto/tools/spade.hpp"

#include "builto/world/world.hpp"

#include <doctest/doctest.h>

#include <cmath>

using namespace builto;
using namespace builto::terrain;
using commands::Cut;
using world::World;

namespace {

void settle(World& world) {
    for (int i = 0; i < 3000 && !world.resting(); ++i) {
        world.tick();
    }
    REQUIRE(world.resting());
}

/// Убрать рыхлую землю вокруг, как если бы её унесли в мешке.
void clear(World& world, Vec3d place) {
    settle(world);
    const Point centre{static_cast<Coord>(place.x * 256), static_cast<Coord>(place.y * 256),
                       static_cast<Coord>(place.z * 256)};
    world.apply(commands::Collect{centre, metres(7), std::int64_t{1} << 40});
    settle(world);
}

/// Ударить туда, куда смотрим.
Cut blow(World& world, Vec3d feet, Vec3d direction) {
    const Hit hit = cast_ray(world.field(), feet + Vec3d{0, 1.65, 0}, normalized(direction), 3.4);
    REQUIRE(hit.found);
    const commands::Dig dig = tools::plan_blow(hit, normalized(direction), feet);
    world.apply(dig);
    clear(world, hit.position);
    return dig.cut;
}

double gap(const World& world, Vec3d from, Vec3d direction) {
    const Hit hit = cast_ray(world.field(), from, direction, 6);
    return hit.found ? std::hypot(hit.position.x - from.x, hit.position.y - from.y,
                                  hit.position.z - from.z)
                     : 6;
}

} // namespace

TEST_CASE("Яма выходит с ровным дном") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    const Vec3d feet{-1.6, world.field().natural_surface(-1.6, 0), 0};
    // Тычем сверху вразброс, как пальцем: дно всё равно должно выйти ровным.
    for (int i = 0; i < 24; ++i) {
        const Vec3d above{0.5 * std::sin(i * 2.3), ground + 1.5, 0.6 * std::cos(i * 1.4)};
        const Hit hit = cast_ray(world.field(), above, {0, -1, 0}, 6);
        REQUIRE(hit.found);
        const commands::Dig dig = tools::plan_blow(hit, {0, -1, 0}, feet);
        CHECK(dig.cut == Cut::Pit);
        world.apply(dig);
        clear(world, hit.position);
    }
    double lowest = 1e9;
    double highest = -1e9;
    for (double x = -0.2; x <= 0.3; x += 0.1) {
        for (double z = -0.5; z <= 0.5; z += 0.1) {
            const double floor = ground + 1 - gap(world, {x, ground + 1, z}, {0, -1, 0});
            lowest = std::min(lowest, floor);
            highest = std::max(highest, floor);
        }
    }
    MESSAGE("глубина от ", ground - highest, " до ", ground - lowest);
    CHECK(ground - highest > 0.7);
    CHECK(highest - lowest < 0.3); // Не больше одного слоя.
}

TEST_CASE("Проход выходит в рост, с ровным полом и без наростов на стенах") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    const double floor = std::floor((ground - 3.5) * 4) / 4;
    // Начальная камера: из неё ведём ход вдоль x, цель гуляет, как палец.
    for (double y = floor + 0.25; y < floor + 2.4; y += 0.25) {
        world.apply(commands::Dig{{0, static_cast<Coord>(y * 256), 0},
                                  {0, static_cast<Coord>(floor * 256), 0},
                                  Cut::Pit});
    }
    clear(world, {0, floor + 1, 0});
    double walked = 0;
    for (int i = 0; i < 30; ++i) {
        const double sway = 0.12 * std::sin(i * 1.7);
        const Vec3d feet{walked, floor, 0};
        const Vec3d look{1, -0.25 + sway, sway};
        CHECK(blow(world, feet, look) == Cut::Passage);
        walked = std::max(walked, gap(world, {0, floor + 1, 0}, {1, 0, 0}) - 1.4);
    }
    MESSAGE("за 30 ударов пройдено ", walked, " м");
    CHECK(walked > 3);
    for (double x = 1; x < walked; x += 0.1) {
        const Vec3d middle{x, floor + 1, 0};
        const double down = gap(world, middle, {0, -1, 0});
        const double up = gap(world, middle, {0, 1, 0});
        CHECK(std::abs(down - 1) < 0.06);
        CHECK(down + up > 1.8);
        CHECK(down + up < 2.2);
        const double left = gap(world, middle, {0, 0, -1});
        const double right = gap(world, middle, {0, 0, 1});
        CHECK(left > 0.6);
        CHECK(right > 0.6);
        CHECK(left + right < 2.2);
    }
}

TEST_CASE("Откопанный со всех сторон кусок не висит в воздухе") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    const auto dig = [&](double x, double y, double z) {
        world.apply(commands::Dig{
            {static_cast<Coord>(x * 256), static_cast<Coord>(y * 256), static_cast<Coord>(z * 256)},
            {metres(-4), static_cast<Coord>(ground * 256), 0},
            Cut::Pocket});
    };
    // Кольцо вокруг столба, потом столб подкапываем снизу.
    for (double y = ground; y > ground - 2.4; y -= 0.3) {
        for (int i = 0; i < 24; ++i) {
            dig(1.2 * std::cos(i * 0.262), y, 1.2 * std::sin(i * 0.262));
        }
        settle(world);
        clear(world, {0, y, 0});
    }
    CHECK(world.field().distance({0, ground - 1, 0}) < 0);
    for (int i = -2; i <= 2; ++i) {
        for (int j = -2; j <= 2; ++j) {
            dig(i * 0.35, ground - 2.1, j * 0.35);
        }
    }
    clear(world, {0, ground - 2, 0});
    CHECK(world.field().distance({0, ground - 1, 0}) > 0);
}
