#include "builto_core_info.hpp"

#include "builto/foundation/version.hpp"

#include <godot_cpp/core/class_db.hpp>

namespace builto::bridge {

godot::String BuiltoCoreInfo::get_version() {
    const std::string_view version = core_version_string();
    return godot::String::utf8(version.data(), static_cast<int64_t>(version.size()));
}

void BuiltoCoreInfo::_bind_methods() {
    godot::ClassDB::bind_static_method("BuiltoCoreInfo", godot::D_METHOD("get_version"),
                                       &BuiltoCoreInfo::get_version);
}

} // namespace builto::bridge
