#include "builto/world/world.hpp"

#include <doctest/doctest.h>

#include <cmath>

using namespace builto;
using namespace builto::terrain;
using world::World;

namespace {

using commands::Cut;

Point at(double x, double y, double z) {
    return {static_cast<Coord>(std::lround(x * 256)), static_cast<Coord>(std::lround(y * 256)),
            static_cast<Coord>(std::lround(z * 256))};
}

std::int64_t total(const World& world, double height) {
    const auto middle = static_cast<std::int64_t>(height * 4);
    std::int64_t sum = 0;
    for (std::int64_t x = -36; x <= 36; ++x) {
        for (std::int64_t z = -36; z <= 36; ++z) {
            for (std::int64_t y = middle - 28; y <= middle + 24; ++y) {
                sum += world.terrain().occupied({x, y, z});
            }
        }
    }
    return sum + world.airborne();
}

void settle(World& world) {
    for (int i = 0; i < 3000 && !world.resting(); ++i) {
        world.tick();
    }
    REQUIRE(world.resting());
}

} // namespace

TEST_CASE("Удар вынимает кусок, и вся вынутая земля остаётся в мире") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    const std::int64_t before = total(world, ground);
    const Point feet = at(-1, ground, 0);
    std::int64_t dug = 0;
    for (int blow = 0; blow < 12; ++blow) {
        const double x = (blow % 3) * 0.4;
        const auto outcome =
            world.apply(commands::Dig{at(x, ground - (blow / 3) * 0.25, 0), feet, Cut::Pit});
        dug += outcome.moved;
        settle(world);
    }
    MESSAGE("12 ударов вынули ", static_cast<double>(dug) / kFillPerCubicMetre, " м3");
    CHECK(dug > kFillPerCubicMetre);
    CHECK(total(world, ground) == before);
    CHECK(world.field().distance({0.4, ground - 0.6, 0}) > 0); // Здесь теперь воздух.
}

TEST_CASE("Земля из ямы ложится одной кучей в стороне, а не обратно") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    const Point feet = at(-1, ground, 0);
    for (int blow = 0; blow < 6; ++blow) {
        world.apply(commands::Dig{at(0, ground - blow * 0.25, 0), feet, Cut::Pit});
        settle(world);
    }
    CHECK(world.field().distance({0, ground - 0.9, 0}) > 0);
    std::int64_t left = 1000;
    std::int64_t right = -1000;
    std::int64_t near = 1000;
    const auto base = static_cast<std::int64_t>(ground * 4);
    for (std::int64_t x = -40; x <= 40; ++x) {
        for (std::int64_t z = -40; z <= 40; ++z) {
            for (std::int64_t y = base - 12; y <= base + 12; ++y) {
                if (world.terrain().loose({x, y, z}) > 0) {
                    left = std::min(left, x);
                    right = std::max(right, x);
                    near = std::min(near, x * x + z * z);
                }
            }
        }
    }
    CHECK(right - left < 20);  // Куча одна.
    CHECK(near > 4 * 4);       // До ямы не достаёт.
}

TEST_CASE("Земля вокруг ямы не поднимается") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    for (int blow = 0; blow < 5; ++blow) {
        world.apply(
            commands::Dig{at(0, ground - blow * 0.25, 0), at(-1.5, ground, 0), Cut::Pit});
    }
    for (int turn = 0; turn < 24; ++turn) {
        for (double away = 0.9; away < 1.6; away += 0.1) {
            const double x = away * std::cos(turn * 0.262);
            const double z = away * std::sin(turn * 0.262);
            const Hit hit = cast_ray(world.field(), {x, ground + 1, z}, {0, -1, 0}, 6);
            REQUIRE(hit.found);
            CHECK(hit.position.y < world.field().natural_surface(x, z) + 0.005);
        }
    }
}

TEST_CASE("Куча у обрыва срывается комьями и ложится на дно") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    // Яма два метра глубиной, вынутое уносим.
    for (int layer = 0; layer < 10; ++layer) {
        for (const double x : {-0.6, 0.0, 0.6}) {
            const Hit hit = cast_ray(world.field(), {x, ground + 1, 0}, {0, -1, 0}, 6);
            if (hit.position.y > ground - 2) {
                world.apply(commands::Dig{at(x, hit.position.y, 0), at(-3, ground, 0), Cut::Pit});
            }
        }
    }
    settle(world);
    world.apply(commands::Collect{at(0, ground, 0), metres(10), 100'000'000});
    settle(world);
    (void)world.take_throws();
    const std::int64_t before = total(world, ground);

    world.apply(commands::Pour{at(2, ground + 1, 1.6), at(0, ground + 0.5, 1.4),
                               2 * kFillPerCubicMetre});
    settle(world);
    int falling = 0;
    for (const world::Throw& clod : world.take_throws()) {
        falling += clod.to.y < static_cast<Coord>((ground - 1) * 256) ? 1 : 0;
    }
    CHECK(falling > 0);
    CHECK(total(world, ground) == before + 2 * kFillPerCubicMetre);
    CHECK(world.loose_at(at(0, ground - 1.8, 0.3)));
}

TEST_CASE("Тонкая земля над проходом рушится и открывает небо") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    const double floor = std::floor((ground - 2.2) * 4) / 4; // Свод тоньше полуметра.
    for (int blow = 0; blow < 12; ++blow) {
        world.apply(commands::Dig{at(blow * 0.33, floor + 0.9, 0), at(-1, floor, 0), Cut::Passage,
                                  1024, 0});
    }
    CHECK_FALSE(cast_ray(world.field(), {2, floor + 1, 0}, {0, 1, 0}, 6).found);
    // Козырька над стенами тоже нет.
    CHECK_FALSE(cast_ray(world.field(), {2, floor + 1, 0.6}, {0, 1, 0}, 6).found);
    settle(world);
}

TEST_CASE("После уборки кучи остаётся чистая трава") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    world.apply(
        commands::Pour{at(1, ground + 1, 0), at(0, ground + 0.5, 0), 2 * kFillPerCubicMetre});
    settle(world);
    // Собираем как игрок: небольшими порциями, пока видно рыхлую землю.
    for (int round = 0; round < 60; ++round) {
        for (int turn = 0; turn < 16; ++turn) {
            const double away = 0.25 + (round % 8) * 0.3;
            const double x = away * std::cos(turn * 0.393);
            const double z = away * std::sin(turn * 0.393);
            const Hit hit = cast_ray(world.field(), {x, ground + 3, z}, {0, -1, 0}, 6);
            const Point place = at(hit.position.x, hit.position.y, hit.position.z);
            if (world.loose_at(place)) {
                world.apply(commands::Collect{place, 154, 2785});
            }
        }
        settle(world);
    }
    std::int64_t left = 0;
    const auto base = static_cast<std::int64_t>(ground * 4);
    for (std::int64_t x = -20; x <= 20; ++x) {
        for (std::int64_t z = -20; z <= 20; ++z) {
            for (std::int64_t y = base - 12; y <= base + 12; ++y) {
                left += world.terrain().loose({x, y, z});
            }
        }
    }
    CHECK(left < kFullCell);
}

TEST_CASE("Собрать и высыпать: сколько взял, столько и вернул") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    const std::int64_t before = total(world, ground);
    const std::int64_t load = kFillPerCubicMetre;
    CHECK(world.apply(commands::Pour{at(1, ground + 1, 0), at(0, ground + 0.5, 0), load}).moved ==
          load);
    settle(world);
    CHECK(total(world, ground) == before + load);
    CHECK(world.loose_at(at(0, ground + 0.3, 0)));

    // Вместе с порцией уходит тонкий слой по краям кучи, поэтому берётся чуть больше.
    const std::int64_t part =
        world.apply(commands::Collect{at(0, ground, 0), metres(4), load / 4}).moved;
    CHECK(part >= load / 4);
    CHECK(part < load / 4 + load / 40);
    settle(world);
    CHECK(world.apply(commands::Collect{at(0, ground, 0), metres(4), load}).moved == load - part);
    CHECK(total(world, ground) == before);
}

TEST_CASE("Три прыжка утрамбовывают насыпь целиком, и только её") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    const std::int64_t before = total(world, ground);
    world.apply(
        commands::Pour{at(1, ground + 1, 0), at(0, ground + 0.5, 0), 2 * kFillPerCubicMetre});
    settle(world);
    // Рядом вторая куча: её прыжки по первой не трогают.
    world.apply(commands::Pour{at(6, ground + 1, 6), at(6, ground + 0.5, 6), kFillPerCubicMetre});
    settle(world);
    const Point top = at(0, ground + 0.6, 0);
    CHECK(world.apply(commands::Stomp{at(-4, ground, 0)}).stomps_left == -1);
    CHECK(world.apply(commands::Stomp{top}).stomps_left == 2);
    CHECK(world.apply(commands::Stomp{top}).stomps_left == 1);
    CHECK(world.loose_at(at(0, ground + 0.4, 0)));
    const auto outcome = world.apply(commands::Stomp{top});
    CHECK(outcome.stomps_left == 0);
    CHECK(outcome.moved == 2 * kFillPerCubicMetre);
    CHECK_FALSE(world.loose_at(at(0, ground + 0.4, 0)));
    CHECK(total(world, ground) == before + 3 * kFillPerCubicMetre);
    CHECK(world.apply(commands::Collect{at(0, ground, 0), metres(4), 1'000'000}).moved == 0);
    CHECK(world.apply(commands::Stomp{top}).stomps_left == -1);
}

TEST_CASE("Дно мира не копается") {
    World world(1);
    for (int i = 0; i < 5; ++i) {
        world.apply(commands::Dig{at(0, 0.2, 0), at(0, 1, 0), Cut::Pit});
    }
    CHECK(world.terrain().occupied({0, 0, 0}) == kFullCell);
}

TEST_CASE("Луч взгляда находит холм и дно ямы") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    const Vec3d eye{0, ground + 1.65, 0};
    const Hit hill = cast_ray(world.field(), eye, {0, -1, 0}, 3);
    REQUIRE(hill.found);
    CHECK(hill.position.y == doctest::Approx(ground).epsilon(0.001));
    CHECK(hill.normal.y > 0.9);
    CHECK_FALSE(cast_ray(world.field(), eye, {0, 1, 0}, 3).found);

    for (int blow = 0; blow < 4; ++blow) {
        world.apply(commands::Dig{at(0, ground - blow * 0.25, 0), at(-2, ground, 0), Cut::Pit});
    }
    const Hit pit = cast_ray(world.field(), eye, {0, -1, 0}, 4);
    REQUIRE(pit.found);
    CHECK(pit.position.y < ground - 0.7);
}
