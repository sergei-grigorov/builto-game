#include "builto/character/character.hpp"
#include "builto/world/world.hpp"

#include <doctest/doctest.h>

#include <algorithm>
#include <cmath>
#include <functional>

using builto::Vec3d;
using builto::character::Character;
using builto::character::Intent;
using builto::terrain::SolidField;

namespace {

constexpr double kTick = 1.0 / 60.0;

/// Земля любой формы, заданная расстоянием до поверхности.
class Shape final : public SolidField {
public:
    explicit Shape(std::function<double(Vec3d)> form) : form_(std::move(form)) {}
    [[nodiscard]] double distance(Vec3d p) const override { return form_(p); }

private:
    std::function<double(Vec3d)> form_;
};

/// Бесконечный склон, поднимается вдоль x.
Shape slope(double degrees) {
    const double angle = degrees * 3.14159265358979 / 180.0;
    return Shape([angle](Vec3d p) { return p.y * std::cos(angle) - p.x * std::sin(angle); });
}

/// Пол на нуле, а после x = 2 - уступ такой высоты.
Shape ledge(double height) {
    return Shape([height](Vec3d p) {
        const double block = std::max(2.0 - p.x, p.y - height);
        return std::min(p.y, block);
    });
}

/// Пол на нуле, а после x = 2 потолок опускается до такой высоты.
Shape low_passage(double height) {
    return Shape([height](Vec3d p) {
        const double roof = std::max(2.0 - p.x, height - p.y);
        return std::min(p.y, roof);
    });
}

void run(Character& body, const Intent& intent, const SolidField& field, double seconds) {
    for (int i = 0; i < static_cast<int>(std::lround(seconds / kTick)); ++i) {
        body.step(intent, field, kTick);
    }
}

Intent walk(double x) {
    Intent intent;
    intent.move_x = x;
    return intent;
}

} // namespace

TEST_CASE("Падает на землю и стоит неподвижно") {
    const Shape flat = slope(0);
    Character body;
    body.place({0, 3, 0});
    CHECK_FALSE(body.grounded());
    run(body, {}, flat, 2);
    CHECK(body.grounded());
    CHECK(std::abs(body.feet().y) < 0.01);
    const Vec3d before = body.feet();
    run(body, {}, flat, 2);
    CHECK(length(body.feet() - before) < 0.005);
}

TEST_CASE("Ходит и бегает с заданной скоростью, полный мешок немного мешает") {
    const Shape flat = slope(0);
    const auto speed = [&](bool running, double burden) {
        Character body;
        body.place({0, 0, 0});
        Intent intent = walk(1);
        intent.run = running;
        intent.burden = burden;
        run(body, intent, flat, 1);
        const double before = body.feet().x;
        run(body, intent, flat, 1);
        return body.feet().x - before;
    };
    CHECK(speed(false, 0) == doctest::Approx(Character::kWalkSpeed).epsilon(0.02));
    CHECK(speed(true, 0) == doctest::Approx(Character::kRunSpeed).epsilon(0.02));
    CHECK(speed(false, 1) == doctest::Approx(Character::kWalkSpeed * 0.85).epsilon(0.02));
}

TEST_CASE("Прыжок поднимает на полметра и не срабатывает в воздухе") {
    const Shape flat = slope(0);
    Character body;
    body.place({0, 0, 0});
    run(body, {}, flat, 0.2);
    Intent jump;
    jump.jump = true;
    double highest = 0;
    for (int i = 0; i < 25; ++i) {
        body.step(jump, flat, kTick);
        highest = std::max(highest, body.feet().y);
    }
    CHECK(highest > 0.45);
    CHECK(highest < 0.6);
}

TEST_CASE("На пологом склоне стоит, на крутом сползает") {
    for (const double degrees : {10.0, 30.0, 45.0}) {
        const Shape hill = slope(degrees);
        Character body;
        body.place({0, 0.5, 0});
        run(body, {}, hill, 1);
        const Vec3d start = body.feet();
        run(body, {}, hill, 3);
        CAPTURE(degrees);
        CHECK(body.grounded());
        CHECK(length(body.feet() - start) < 0.05);
    }
    const Shape cliff = slope(60);
    Character body;
    body.place({0, 0.5, 0});
    run(body, {}, cliff, 2);
    CHECK_FALSE(body.grounded());
    CHECK(body.feet().x < -1);
}

TEST_CASE("Под низким потолком пригибается и замедляется, под 50 сантиметров ползёт") {
    double previous_speed = 100;
    for (const double height : {1.6, 1.2, 0.8, 0.56}) {
        const Shape passage = low_passage(height);
        Character body;
        body.place({0, 0, 0});
        run(body, walk(1), passage, 3);
        CAPTURE(height);
        REQUIRE(body.feet().x > 2.5); // Вошёл.
        CHECK(body.height() < height);
        CHECK(body.height() > height - 0.2);
        const double before = body.feet().x;
        run(body, walk(1), passage, 1);
        const double speed = body.feet().x - before;
        CHECK(speed > 0.8);
        CHECK(speed < previous_speed);
        previous_speed = speed;
        // Обратно на простор - распрямляется.
        run(body, walk(-1), passage, 12);
        CHECK(body.feet().x < 1);
        CHECK(body.height() == doctest::Approx(Character::kStandHeight).epsilon(0.03));
    }
}

TEST_CASE("В щель ниже полуметра не лезет") {
    const Shape crack = low_passage(0.35);
    Character body;
    body.place({0, 0, 0});
    run(body, walk(1), crack, 3);
    CHECK(body.feet().x < 2.0);
    CHECK(body.height() > 1.5);
}

TEST_CASE("На невысокий уступ шагает сам, на край по грудь - прыжком, выше - никак") {
    const auto reaches = [](double height, bool jump) {
        const Shape step = ledge(height);
        Character body;
        body.place({0, 0, 0});
        Intent intent = walk(1);
        intent.jump = jump;
        run(body, intent, step, 3);
        return body.feet().x > 2.3 && body.feet().y > height - 0.05;
    };
    CHECK(reaches(0.2, false));
    CHECK(reaches(0.4, false));
    CHECK_FALSE(reaches(0.8, false));
    CHECK(reaches(0.8, true));
    CHECK(reaches(1.25, true));
    CHECK_FALSE(reaches(2.2, true));
}

TEST_CASE("Бег по настоящим холмам не отрывает от земли и не проваливает") {
    const builto::world::World world(11);
    Character body;
    body.place({0, world.field().natural_surface(0, 0) + 1, 0});
    run(body, {}, world.field(), 1);
    double heading = 0;
    double worst = 0;
    int airborne = 0;
    for (int i = 0; i < 60 * 60; ++i) {
        heading += 0.004;
        Intent intent;
        intent.move_x = std::cos(heading);
        intent.move_z = std::sin(heading);
        intent.run = true;
        body.step(intent, world.field(), kTick);
        const Vec3d feet = body.feet();
        airborne += body.grounded() ? 0 : 1;
        worst = std::max(worst, std::abs(feet.y - world.field().natural_surface(feet.x, feet.z)));
    }
    CHECK(airborne == 0);
    CHECK(worst < 0.06);
}

TEST_CASE("Быстрое падение не проходит сквозь землю") {
    const Shape flat = slope(0);
    Character body;
    body.place({0, 200, 0});
    double lowest = 200;
    for (int i = 0; i < 60 * 12; ++i) {
        body.step({}, flat, kTick);
        lowest = std::min(lowest, body.feet().y);
    }
    CHECK(lowest > -0.05);
    CHECK(body.grounded());
}

TEST_CASE("По кнопке приседает и встаёт") {
    const builto::world::World world(1);
    Character body;
    body.place({0, world.field().natural_surface(0, 0), 0});
    for (int i = 0; i < 60; ++i) {
        body.step({.crouch = true}, world.field(), 1.0 / 60);
    }
    CHECK(body.height() < 1.3);
    CHECK(body.grounded());
    for (int i = 0; i < 60; ++i) {
        body.step({}, world.field(), 1.0 / 60);
    }
    CHECK(body.height() == doctest::Approx(Character::kStandHeight).epsilon(0.03));
}

TEST_CASE("Копает яму под собой, стоит на дне и выбирается прыжком") {
    using namespace builto;
    world::World world(1);
    const double ground = world.field().natural_surface(0, 0);
    Character body;
    body.place({0, ground, 0});
    const auto point = [](Vec3d p) {
        return terrain::Point{static_cast<Coord>(std::floor(p.x * 256)),
                              static_cast<Coord>(std::floor(p.y * 256)),
                              static_cast<Coord>(std::floor(p.z * 256))};
    };
    for (int blow = 0; blow < 40 && body.feet().y > ground - 0.95; ++blow) {
        const double angle = blow * 2.4;
        const double reach = blow % 3 == 0 ? 0.0 : 0.45;
        const Vec3d target{std::cos(angle) * reach, body.feet().y - 0.1, std::sin(angle) * reach};
        world.apply(commands::Dig{point(target), point(body.feet()), commands::Cut::Pit});
        for (int i = 0; i < 24; ++i) {
            if (i % 2 == 0) {
                world.tick();
            }
            body.step({}, world.field(), kTick);
        }
    }
    const double depth = ground - body.feet().y;
    MESSAGE("глубина ямы ", depth, " м");
    CHECK(depth > 0.8);
    CHECK(body.grounded());
    CHECK(world.field().distance(body.feet() + Vec3d{0, 0.3, 0}) > 0);

    Intent out = walk(1);
    out.jump = true;
    run(body, out, world.field(), 4);
    CHECK(body.feet().x > 1.0);
    CHECK(body.feet().y > ground - 0.5);
}
