#include "builto_look.hpp"

#include "builto/look/dab_texture.hpp"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/error_macros.hpp>

#include <algorithm>

namespace builto::bridge {

godot::PackedByteArray BuiltoLook::make_dabs(int size, int cells) {
    ERR_FAIL_COND_V(size < 1 || (size & (size - 1)) != 0 || cells < 3, godot::PackedByteArray());
    const auto pixels = look::DabTexture::make(size, cells);
    godot::PackedByteArray result;
    result.resize(static_cast<int64_t>(pixels.size()));
    std::copy(pixels.begin(), pixels.end(), result.ptrw());
    return result;
}

void BuiltoLook::_bind_methods() {
    godot::ClassDB::bind_static_method("BuiltoLook", godot::D_METHOD("make_dabs", "size", "cells"),
                                       &BuiltoLook::make_dabs);
}

} // namespace builto::bridge
