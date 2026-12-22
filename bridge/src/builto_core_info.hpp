#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/string.hpp>

namespace builto::bridge {

/// Сведения о ядре для экрана и диагностики.
class BuiltoCoreInfo final : public godot::RefCounted {
    GDCLASS(BuiltoCoreInfo, godot::RefCounted)

public:
    [[nodiscard]] static godot::String get_version();

protected:
    static void _bind_methods();
};

} // namespace builto::bridge
