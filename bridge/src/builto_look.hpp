#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>

namespace builto::bridge {

/// Рисунки, которые ядро готовит для шейдеров.
class BuiltoLook final : public godot::RefCounted {
    GDCLASS(BuiltoLook, godot::RefCounted)

public:
    /// Текстура мазков, RGBA8: сторона size точек, cells мазков вдоль стороны,
    /// вместе с уменьшенными копиями.
    [[nodiscard]] static godot::PackedByteArray make_dabs(int size, int cells);

protected:
    static void _bind_methods();
};

} // namespace builto::bridge
