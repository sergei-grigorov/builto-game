#pragma once

#include "builto/character/character.hpp"
#include "builto_world.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/vector3.hpp>

namespace builto::bridge {

/// Тело игрока для GDScript. Шагает постоянными тиками внутри открытого мира.
class BuiltoCharacter final : public godot::RefCounted {
    GDCLASS(BuiltoCharacter, godot::RefCounted)

public:
    void place(const godot::Vector3& feet);

    /// move - направление в плоскости мира: x вдоль X, y вдоль Z.
    void step(BuiltoWorld* world, const godot::Vector2& move, bool run, bool jump, double delta);

    [[nodiscard]] godot::Vector3 get_feet() const;
    [[nodiscard]] bool is_grounded() const { return body_.grounded(); }
    [[nodiscard]] static double get_eye_height() { return character::Character::kEyeHeight; }

protected:
    static void _bind_methods();

private:
    character::Character body_;
};

} // namespace builto::bridge
