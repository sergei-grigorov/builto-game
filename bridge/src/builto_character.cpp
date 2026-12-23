#include "builto_character.hpp"

#include <godot_cpp/core/class_db.hpp>

namespace builto::bridge {

void BuiltoCharacter::place(const godot::Vector3& feet) {
    body_.place(
        {static_cast<double>(feet.x), static_cast<double>(feet.y), static_cast<double>(feet.z)});
}

void BuiltoCharacter::step(BuiltoWorld* world, const godot::Vector2& move, bool run, bool jump,
                           bool crouch, double burden, double delta) {
    if (world == nullptr || world->field() == nullptr) {
        return;
    }
    body_.step(
        {static_cast<double>(move.x), static_cast<double>(move.y), run, jump, crouch, burden},
        *world->field(), delta);
}

godot::Vector3 BuiltoCharacter::get_feet() const {
    const Vec3d feet = body_.feet();
    return {static_cast<real_t>(feet.x), static_cast<real_t>(feet.y), static_cast<real_t>(feet.z)};
}

void BuiltoCharacter::_bind_methods() {
    using godot::ClassDB;
    using godot::D_METHOD;
    ClassDB::bind_method(D_METHOD("place", "feet"), &BuiltoCharacter::place);
    ClassDB::bind_method(
        D_METHOD("step", "world", "move", "run", "jump", "crouch", "burden", "delta"),
        &BuiltoCharacter::step);
    ClassDB::bind_method(D_METHOD("get_feet"), &BuiltoCharacter::get_feet);
    ClassDB::bind_method(D_METHOD("is_grounded"), &BuiltoCharacter::is_grounded);
    ClassDB::bind_method(D_METHOD("get_height"), &BuiltoCharacter::get_height);
    ClassDB::bind_method(D_METHOD("get_eye_height"), &BuiltoCharacter::get_eye_height);
}

} // namespace builto::bridge
