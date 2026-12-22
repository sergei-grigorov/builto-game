#include "builto/character/character.hpp"

#include <doctest/doctest.h>

#include <algorithm>
#include <cmath>

using builto::Vec3d;
using builto::character::Character;
using builto::character::Intent;
using builto::terrain::HillsField;
using builto::terrain::SolidField;

namespace {

constexpr double kTick = 1.0 / 60.0;

/// Бесконечный склон, поднимается вдоль x.
class Slope final : public SolidField {
public:
    explicit Slope(double degrees) : angle_(degrees * 3.14159265358979 / 180.0) {}
    [[nodiscard]] double distance(Vec3d p) const noexcept override {
        return p.y * std::cos(angle_) - p.x * std::sin(angle_);
    }

private:
    double angle_;
};

void run(Character& body, const Intent& intent, const SolidField& field, double seconds) {
    for (int i = 0; i < static_cast<int>(std::lround(seconds / kTick)); ++i) {
        body.step(intent, field, kTick);
    }
}

} // namespace

TEST_CASE("Падает на землю и стоит неподвижно") {
    const Slope flat(0);
    Character body;
    body.place({0, 3, 0});
    CHECK_FALSE(body.grounded());
    run(body, {}, flat, 2);
    CHECK(body.grounded());
    CHECK(body.feet().y == doctest::Approx(0).epsilon(0.001));
    CHECK(length(body.velocity()) < 0.001);
}

TEST_CASE("Ходит и бегает с заданной скоростью") {
    const Slope flat(0);
    for (const bool running : {false, true}) {
        Character body;
        body.place({0, 0, 0});
        run(body, {1, 0, running, false}, flat, 1);
        const double before = body.feet().x;
        run(body, {1, 0, running, false}, flat, 1);
        CHECK(
            body.feet().x - before ==
            doctest::Approx(running ? Character::kRunSpeed : Character::kWalkSpeed).epsilon(0.01));
    }
}

TEST_CASE("Прыжок поднимает на полметра и не срабатывает в воздухе") {
    const Slope flat(0);
    Character body;
    body.place({0, 0, 0});
    run(body, {}, flat, 0.2);
    double highest = 0;
    for (int i = 0; i < 25; ++i) {
        body.step({0, 0, false, true}, flat, kTick);
        highest = std::max(highest, body.feet().y);
    }
    CHECK(highest > 0.45);
    CHECK(highest < 0.6);
}

TEST_CASE("На пологом склоне стоит, на крутом сползает") {
    for (const double degrees : {10.0, 30.0, 45.0}) {
        const Slope slope(degrees);
        Character body;
        body.place({0, 0.5, 0});
        run(body, {}, slope, 1);
        const Vec3d start = body.feet();
        run(body, {}, slope, 3);
        CAPTURE(degrees);
        CHECK(body.grounded());
        CHECK(length(body.feet() - start) < 0.01);
    }
    const Slope cliff(60);
    Character body;
    body.place({0, 0.5, 0});
    run(body, {}, cliff, 2);
    CHECK_FALSE(body.grounded());
    CHECK(body.feet().x < -1);
}

TEST_CASE("На крутой подъём идёт медленнее, на стену не забирается") {
    const auto climb = [](double degrees) {
        const Slope slope(degrees);
        Character body;
        body.place({0, 0.5, 0});
        run(body, {}, slope, 1);
        const double before = body.feet().x;
        run(body, {1, 0, false, false}, slope, 1);
        return body.feet().x - before;
    };
    CHECK(climb(15) > climb(40));
    CHECK(climb(40) > 1.0);
    CHECK(climb(65) < 0.3);
}

TEST_CASE("Бег по холмам не отрывает от земли и не проваливает") {
    const builto::worldgen::HillsGenerator generator(11);
    const HillsField field(generator);
    Character body;
    body.place({0, field.surface(0, 0) + 1, 0});
    run(body, {}, field, 1);
    double heading = 0;
    for (int i = 0; i < 60 * 60; ++i) {
        heading += 0.004;
        body.step({std::cos(heading), std::sin(heading), true, false}, field, kTick);
        const Vec3d feet = body.feet();
        REQUIRE(body.grounded());
        REQUIRE(std::abs(feet.y - field.surface(feet.x, feet.z)) < 0.05);
    }
}

TEST_CASE("Быстрое падение не проходит сквозь землю") {
    const Slope flat(0);
    Character body;
    body.place({0, 200, 0});
    double lowest = 200;
    for (int i = 0; i < 60 * 12; ++i) {
        body.step({}, flat, kTick);
        lowest = std::min(lowest, body.feet().y);
    }
    CHECK(lowest > -0.01);
    CHECK(body.grounded());
}
