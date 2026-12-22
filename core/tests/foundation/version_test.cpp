#include "builto/foundation/version.hpp"

#include <doctest/doctest.h>

#include <string>

using builto::Version;

TEST_CASE("Версии сравниваются по старшинству цифр") {
    CHECK(Version{0, 2, 0} > Version{0, 1, 9});
    CHECK(Version{1, 0, 0} > Version{0, 99, 99});
    CHECK(Version{0, 1, 1} > Version{0, 1, 0});
    CHECK(Version{0, 1, 0} == Version{0, 1, 0});
}

TEST_CASE("Строка версии совпадает с её числами") {
    const Version version = builto::core_version();
    const std::string expected = std::to_string(version.major) + "." +
                                 std::to_string(version.minor) + "." +
                                 std::to_string(version.patch);
    CHECK(builto::core_version_string() == expected);
}
