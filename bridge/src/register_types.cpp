#include "builto_character.hpp"
#include "builto_core_info.hpp"
#include "builto_look.hpp"
#include "builto_world.hpp"

#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

namespace {

void initialize(godot::ModuleInitializationLevel level) {
    if (level == godot::MODULE_INITIALIZATION_LEVEL_SCENE) {
        GDREGISTER_CLASS(builto::bridge::BuiltoCoreInfo);
        GDREGISTER_CLASS(builto::bridge::BuiltoLook);
        GDREGISTER_RUNTIME_CLASS(builto::bridge::BuiltoWorld);
        GDREGISTER_CLASS(builto::bridge::BuiltoCharacter);
    }
}

void terminate(godot::ModuleInitializationLevel /*level*/) {}

} // namespace

/// Точка входа, которую Godot находит по имени из builto.gdextension.
extern "C" GDExtensionBool GDE_EXPORT
builto_bridge_init(GDExtensionInterfaceGetProcAddress get_proc_address,
                   GDExtensionClassLibraryPtr library, GDExtensionInitialization* initialization) {
    const godot::GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
    init.register_initializer(initialize);
    init.register_terminator(terminate);
    init.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
    return init.init();
}
