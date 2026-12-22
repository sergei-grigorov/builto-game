add_library(
    builto_bridge SHARED
    src/builto_character.cpp
    src/builto_core_info.cpp
    src/builto_look.cpp
    src/builto_world.cpp
    src/register_types.cpp
)
target_link_libraries(builto_bridge PRIVATE builto::core godot-cpp)
builto_configure_target(builto_bridge)

get_target_property(BUILTO_GODOT_SUFFIX godot-cpp GODOTCPP_SUFFIX)
set_target_properties(
    builto_bridge
    PROPERTIES
        PREFIX "lib"
        OUTPUT_NAME "builto${BUILTO_GODOT_SUFFIX}"
        LIBRARY_OUTPUT_DIRECTORY "$<1:${PROJECT_SOURCE_DIR}/game/native/bin>"
)

if(NOT BUILTO_SANITIZE AND NOT CMAKE_BUILD_TYPE STREQUAL "Debug")
    target_link_options(builto_bridge PRIVATE -s -Wl,--gc-sections)
endif()
