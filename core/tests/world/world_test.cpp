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
        const double depth = (blow / 3) * 0.35 + 0.15;
        const auto outcome =
            world.apply(commands::Dig{at(x, ground - depth, 0), feet, Cut::Pocket});
        dug += outcome.moved;
        settle(world);
    }
    MESSAGE("12 ударов вынули ", static_cast<double>(dug) / kFillPerCubicMetre, " м3");
    CHECK(dug > kFillPerCubicMetre);
    CHECK(total(world, ground) == before);
    CHECK(world.field().distance({0.4, ground - 0.8, 0}) > 0); // Здесь теперь воздух.
}

TEST_CASE("Из неглубокой ямы земля ложится на край, а не обратно") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    const Point feet = at(-1, ground, 0);
    for (int blow = 0; blow < 6; ++blow) {
        world.apply(commands::Dig{at(0, ground - 0.15 - blow * 0.15, 0), feet, Cut::Pocket});
        settle(world);
    }
    CHECK(world.field().distance({0, ground - 0.9, 0}) > 0);
    CHECK_FALSE(world.loose_at(at(0, ground - 0.9, 0)));
}

TEST_CASE("В глубокой шахте земля остаётся внизу") {
    World world(1);
    const double ground = world.field().natural_surface(0, 0);
    // Готовый колодец два на два метра глубиной три метра, вынутое из него уносим.
    const double floor = ground - 3;
    for (double x = -1; x <= 1; x += 0.35) {
        for (double z = -1; z <= 1; z += 0.35) {
            for (double y = ground; y > floor; y -= 0.35) {
                world.apply(commands::Dig{at(x, y, z), at(-3, ground, 0), Cut::Pocket});
            }
        }
    }
    settle(world);
    for (double y = floor - 1; y < ground + 3; y += 1.5) {
        world.apply(commands::Collect{at(0, y, 0), metres(10), 100'000'000});
    }
    settle(world);
    REQUIRE_FALSE(world.loose_at(at(0, floor, 0)));

    world.apply(commands::Dig{at(0.9, floor + 0.2, 0), at(0, floor, 0), Cut::Pocket});
    settle(world);
    std::int64_t inside = 0;
    std::int64_t outside = 0;
    const auto base = static_cast<std::int64_t>(ground * 4);
    for (std::int64_t x = -30; x <= 30; ++x) {
        for (std::int64_t z = -30; z <= 30; ++z) {
            for (std::int64_t y = base - 20; y <= base + 10; ++y) {
                (y < base - 4 ? inside : outside) += world.terrain().loose({x, y, z});
            }
        }
    }
    CHECK(inside > 0);
    CHECK(outside == 0);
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

    CHECK(world.apply(commands::Collect{at(0, ground, 0), metres(4), load / 4}).moved == load / 4);
    settle(world);
    CHECK(world.apply(commands::Collect{at(0, ground, 0), metres(4), load}).moved ==
          load - load / 4);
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
        world.apply(commands::Dig{at(0, 0.2, 0), at(0, 1, 0), Cut::Pocket});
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
        world.apply(commands::Dig{at(0, ground - blow * 0.2, 0), at(-2, ground, 0), Cut::Pocket});
    }
    const Hit pit = cast_ray(world.field(), eye, {0, -1, 0}, 4);
    REQUIRE(pit.found);
    CHECK(pit.position.y < ground - 0.7);
}
