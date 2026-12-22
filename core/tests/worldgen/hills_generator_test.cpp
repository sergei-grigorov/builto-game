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
    CHECK(HillsGenerator(0).fingerprint() == 0x5904DDDAU);
    CHECK(HillsGenerator(1).fingerprint() == 0x35E1AF6EU);
    CHECK(HillsGenerator(0xFFFFFFFFFFFFFFFFULL).fingerprint() == 0xE888C48FU);
}

TEST_CASE("Холмы лёгкие: высота в пределах, склоны проходимы пешком") {
    for (const std::uint64_t seed : {0ULL, 1ULL, 7ULL, 123456789ULL}) {
        const HillsGenerator generator(seed);
        FineHeight lowest = HillsGenerator::kMaxHeight;
        FineHeight highest = HillsGenerator::kMinHeight;
        double steepest = 0.0;
        int clipped = 0;
        for (int i = 0; i < 400; ++i) {
            for (int j = 0; j < 400; ++j) {
                const Coord x = metres(5 * (i - 200));
                const Coord z = metres(5 * (j - 200));
                const FineHeight here = generator.height(x, z);
                lowest = std::min(lowest, here);
                highest = std::max(highest, here);
                clipped +=
                    (here == HillsGenerator::kMinHeight || here == HillsGenerator::kMaxHeight);
                const double dx = generator.height(x + metres(1), z) - here;
                const double dz = generator.height(x, z + metres(1)) - here;
                steepest = std::max(steepest, std::hypot(dx, dz) / kFinePerMetre);
            }
        }
        CAPTURE(seed);
        MESSAGE("сид ", seed, ": высоты ", lowest / double{kFinePerMetre}, " - ",
                highest / double{kFinePerMetre}, " м, уклон до ", steepest);
        CHECK(highest - lowest > 9 * kFinePerMetre);
        CHECK(clipped == 0);
        CHECK(steepest < 0.6); // 31 градус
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
