#include "builto/worldgen/hills_generator.hpp"

#include <doctest/doctest.h>

#include <algorithm>
#include <cmath>
#include <cstdlib>

using builto::Coord;
using builto::FineHeight;
using builto::kFinePerMetre;
using builto::metres;
using builto::worldgen::HillsGenerator;

TEST_CASE("Деление вниз работает по обе стороны нуля") {
    CHECK(builto::floor_div(7, 4) == 1);
    CHECK(builto::floor_div(-1, 4) == -1);
    CHECK(builto::floor_div(-4, 4) == -1);
    CHECK(builto::floor_div(-5, 4) == -2);
}

TEST_CASE("Один сид даёт один мир, разные - разные") {
    CHECK(HillsGenerator(42).fingerprint() == HillsGenerator(42).fingerprint());
    CHECK(HillsGenerator(42).fingerprint() != HillsGenerator(43).fingerprint());
}

TEST_CASE("Высоты не меняются между сборками и устройствами") {
    // Проверка упала - изменился алгоритм. Старые миры сломаются: нужна новая GeneratorVersion.
    CHECK(HillsGenerator(0).fingerprint() == 0x29CC2FD9U);
    CHECK(HillsGenerator(1).fingerprint() == 0x95AEC241U);
    CHECK(HillsGenerator(0xFFFFFFFFFFFFFFFFULL).fingerprint() == 0xF09EF47BU);
}

TEST_CASE("Равнина плоская, холмы пологие, ям и бугров нет") {
    for (const std::uint64_t seed : {0ULL, 1ULL, 7ULL, 123456789ULL}) {
        const HillsGenerator generator(seed);
        FineHeight lowest = HillsGenerator::kMaxHeight;
        FineHeight highest = 0;
        double steepest = 0.0;
        double bent = 0.0;
        int plain = 0;
        constexpr int kSide = 400;
        for (int i = 0; i < kSide; ++i) {
            for (int j = 0; j < kSide; ++j) {
                const Coord x = metres(5 * (i - kSide / 2));
                const Coord z = metres(5 * (j - kSide / 2));
                const FineHeight here = generator.height(x, z);
                lowest = std::min(lowest, here);
                highest = std::max(highest, here);
                plain += here == HillsGenerator::kMinHeight ? 1 : 0;
                const double dx = generator.height(x + metres(1), z) - here;
                const double dz = generator.height(x, z + metres(1)) - here;
                steepest = std::max(steepest, std::hypot(dx, dz) / kFinePerMetre);
                // На сколько середина четырёхметрового отрезка отходит от прямой.
                const double middle =
                    (generator.height(x + metres(2), z) + generator.height(x - metres(2), z)) / 2.0;
                bent = std::max(bent, std::abs(middle - here) / kFinePerMetre);
            }
        }
        CAPTURE(seed);
        MESSAGE("сид ", seed, ": высоты ", lowest / double{kFinePerMetre}, " - ",
                highest / double{kFinePerMetre}, " м, уклон до ", steepest, ", изгиб до ", bent,
                " м, равнины ", 100 * plain / (kSide * kSide), "%");
        CHECK(lowest == HillsGenerator::kMinHeight);
        CHECK(highest > HillsGenerator::kMinHeight + 6 * kFinePerMetre);
        CHECK(steepest < 0.25); // 14 градусов
        CHECK(bent < 0.03);
        CHECK(plain > kSide * kSide * 35 / 100);
    }
}

TEST_CASE("Поверхность непрерывна, в том числе на границах ячеек шума и около нуля") {
    const HillsGenerator generator(5);
    for (const Coord centre : {Coord{0}, metres(128), metres(-128), metres(1'000'000)}) {
        for (Coord offset = -64; offset < 64; ++offset) {
            const FineHeight a = generator.height(centre + offset, centre);
            const FineHeight b = generator.height(centre + offset + 1, centre);
            // Соседние точки в 4 мм друг от друга.
            CHECK(std::abs(a - b) < kFinePerMetre / 256);
        }
    }
}
