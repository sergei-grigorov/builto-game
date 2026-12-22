#pragma once

#include <compare>
#include <cstdint>
#include <string_view>

namespace builto {

/// Семантическая версия: major.minor.patch.
struct Version {
    std::uint16_t major = 0;
    std::uint16_t minor = 0;
    std::uint16_t patch = 0;

    friend constexpr auto operator<=>(const Version&, const Version&) = default;
};

/// Версия, с которой собрано ядро.
[[nodiscard]] Version core_version() noexcept;

/// Та же версия строкой, например "0.1.0".
[[nodiscard]] std::string_view core_version_string() noexcept;

} // namespace builto
