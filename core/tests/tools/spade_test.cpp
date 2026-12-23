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
        CHECK(down + up > 1.65);
        CHECK(down + up < 2.1);
        const double left = gap(world, middle, {0, 0, -1});
        const double right = gap(world, middle, {0, 0, 1});
        CHECK(left > 0.6);
        CHECK(right > 0.6);
        CHECK(left + right < 2.3);
    }
}

TEST_CASE("Проход ведут под уклон вниз и вверх, пол выходит ровной плоскостью") {
    for (const double look : {-0.7, 0.6}) {
        World world(1);
        const double ground = world.field().natural_surface(0, 0);
        const double floor = std::floor((ground - 9) * 4) / 4;
        for (double y = floor + 0.25; y < floor + 2.4; y += 0.25) {
            world.apply(commands::Dig{{0, static_cast<Coord>(y * 256), 0},
                                      {0, static_cast<Coord>(floor * 256), 0},
                                      Cut::Pit});
        }
        clear(world, {0, floor + 1, 0});
        // Копающий идёт следом: стоит на полу в метре с небольшим от забоя.
        Vec3d feet{0, floor, 0};
        for (int i = 0; i < 40; ++i) {
            const Vec3d direction = normalized(Vec3d{1, look, 0.05 * std::sin(i * 1.3)});
            const Hit hit = cast_ray(world.field(), feet + Vec3d{0, 1.5, 0}, direction, 4.5);
            REQUIRE(hit.found);
            const commands::Dig dig = tools::plan_blow(hit, direction, feet);
            if (dig.cut == Cut::Passage) {
                CHECK((dig.slope < 0) == (look < 0));
                world.apply(dig);
            }
            clear(world, hit.position);
            const double face = gap(world, feet + Vec3d{0, 0.9, 0}, {1, 0, 0});
            if (face > 1.3) {
                feet.x += 0.2;
                feet.y = feet.y + 1.2 - gap(world, feet + Vec3d{0, 1.2, 0}, {0, -1, 0});
            }
        }
        MESSAGE("наклон взгляда ", look, ": прошёл ", feet.x, " м, высота ", feet.y - floor);
        CHECK(feet.x > 3);
        CHECK(std::abs(feet.y - floor) > 1);
        // Высота пола меняется равномерно, без ступенек.
        const auto height = [&](double x) {
            const double y = floor + (feet.y - floor) * x / feet.x + 0.9;
            return y - gap(world, {x, y, 0}, {0, -1, 0});
        };
        const double slope = (height(feet.x - 0.5) - height(1.5)) / (feet.x - 2);
        for (double x = 1.5; x < feet.x - 0.5; x += 0.1) {
            CHECK(std::abs(height(x) - height(1.5) - slope * (x - 1.5)) < 0.09);
        }
    }
}

TEST_CASE("Край ямы сверху срезается целиком, козырька не остаётся") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    const Vec3d feet{-3, world.field().natural_surface(-3, 0), 0};
    for (int i = 0; i < 6; ++i) {
        const Hit hit = cast_ray(world.field(), {0, ground + 1, 0}, {0, -1, 0}, 6);
        world.apply(tools::plan_blow(hit, {0, -1, 0}, feet));
    }
    clear(world, {0, ground, 0});
    const Vec3d eye{-0.4, ground + 0.3, 0};
    const Vec3d direction = normalized(Vec3d{1, -1.0, 0});
    for (int i = 0; i < 4; ++i) {
        const Hit hit = cast_ray(world.field(), eye, direction, 5);
        const commands::Dig dig = tools::plan_blow(hit, direction, feet);
        if (dig.cut == Cut::Shave) {
            world.apply(dig);
        }
    }
    clear(world, {0, ground, 0});
    const Hit wall = cast_ray(world.field(), {0, ground - 0.6, 0}, {1, 0, 0}, 4);
    REQUIRE(wall.found);
    CHECK(wall.position.x > 0.9);
    CHECK_FALSE(cast_ray(world.field(), wall.position - Vec3d{0.1, 0, 0}, {0, 1, 0}, 4).found);
}

TEST_CASE("Откопанный со всех сторон кусок не висит в воздухе") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    const Vec3d feet{-6, ground, 0};
    // Кольцевая яма вокруг столба, потом столб подкапываем снизу.
    for (int layer = 0; layer < 14; ++layer) {
        for (int i = 0; i < 24; ++i) {
            const double x = 1.9 * std::cos(i * 0.262);
            const double z = 1.9 * std::sin(i * 0.262);
            const Hit hit = cast_ray(world.field(), {x, ground + 1, z}, {0, -1, 0}, 8);
            if (hit.position.y > ground - 3.2) {
                world.apply(tools::plan_blow(hit, {0, -1, 0}, feet));
            }
        }
        clear(world, {0, ground, 0});
    }
    CHECK(world.field().distance({0, ground - 1, 0}) < 0);
    const Hit floor = cast_ray(world.field(), {-1.9, ground, 0}, {0, -1, 0}, 8);
    for (int i = 0; i < 12; ++i) {
        const double x = -1.0 + i * 0.25;
        for (const double z : {-0.8, 0.0, 0.8}) {
            world.apply(commands::Dig{
                {static_cast<Coord>(x * 256), static_cast<Coord>((floor.position.y + 0.9) * 256),
                 static_cast<Coord>(z * 256)},
                {static_cast<Coord>(-1.9 * 256), static_cast<Coord>(floor.position.y * 256), 0},
                Cut::Passage,
                1024,
                0});
        }
    }
    clear(world, {0, ground - 2, 0});
    CHECK(world.field().distance({0, ground - 1, 0}) > 0);
}
