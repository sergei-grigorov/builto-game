#include "builto/foundation/version.hpp"

#include "version_config.hpp"

namespace builto {

Version core_version() noexcept {
    return {BUILTO_VERSION_MAJOR, BUILTO_VERSION_MINOR, BUILTO_VERSION_PATCH};
}

std::string_view core_version_string() noexcept {
    return BUILTO_VERSION_STRING;
}

} // namespace builto
