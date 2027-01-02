#include "builto/song.hpp"

#include <doctest/doctest.h>

#include <cmath>
#include <limits>

namespace {

/// Основной тон куска записи: сдвиг, при котором звук больше всего похож на себя.
double tone(const std::vector<std::int16_t>& x, std::size_t from, std::size_t n, int rate) {
    double best = 0.0;
    std::size_t at = 1;
    for (std::size_t lag = static_cast<std::size_t>(rate / 500); lag < static_cast<std::size_t>(rate / 70); ++lag) {
        double sum = 0.0;
        for (std::size_t i = from; i < from + n; ++i) {
            sum += static_cast<double>(x[i]) * x[i + lag];
        }
        if (sum > best * 1.02) {
            best = sum;
            at = lag;
        }
    }
    return static_cast<double>(rate) / static_cast<double>(at);
}

} // namespace

TEST_CASE("голос попадает в ноты, а в паузе молчит") {
    constexpr int rate = 22050;
    const float rest = std::numeric_limits<float>::quiet_NaN();
    const std::vector<builto::Note> notes = {{0.0F, 0.6F, 0, 1}, {7.0F, 0.6F, 1, 1}, {rest, 0.5F, 0, 0}, {12.0F, 0.6F, 5, 1}};
    const auto x = builto::sing(notes, builto::Singer{130.8F, 1.0F, 0.2F, 0.0F, 3}, rate);
    REQUIRE(x.size() > static_cast<std::size_t>(rate * 2));
    const auto at = [&](double sec) { return static_cast<std::size_t>(sec * rate); };
    CHECK(tone(x, at(0.3), 2048, rate) == doctest::Approx(130.8).epsilon(0.03));
    CHECK(tone(x, at(0.9), 2048, rate) == doctest::Approx(196.0).epsilon(0.03));
    CHECK(tone(x, at(2.0), 2048, rate) == doctest::Approx(261.6).epsilon(0.03));
    int loud = 0;
    for (std::size_t i = at(1.4); i < at(1.68); ++i) {
        loud = std::max(loud, std::abs(static_cast<int>(x[i])));
    }
    CHECK(loud < 700);
}

TEST_CASE("один и тот же певец поёт одинаково, разные - по-разному") {
    const std::vector<builto::Note> notes = {{0.0F, 0.4F, 0, 2}, {3.0F, 0.4F, 3, 3}};
    builto::Singer who;
    const auto a = builto::sing(notes, who, 16000);
    CHECK(a == builto::sing(notes, who, 16000));
    who.seed = 9;
    CHECK(a != builto::sing(notes, who, 16000));
}
