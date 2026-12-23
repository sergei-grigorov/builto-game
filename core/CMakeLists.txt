add_library(
    builto_core STATIC
    src/character/character.cpp
    src/foundation/version.cpp
    src/meshing/mound_builder.cpp
    src/meshing/rim_builder.cpp
    src/meshing/surface_nets.cpp
    src/meshing/tile_mesher.cpp
    src/soil/loose_soil.cpp
    src/terrain/solid_field.cpp
    src/terrain/terrain_store.cpp
    src/terrain/tile_streamer.cpp
    src/world/world.cpp
    src/tools/spade.cpp
    src/worldgen/hills_generator.cpp
)
add_library(builto::core ALIAS builto_core)

configure_file(
    src/foundation/version_config.hpp.in
    "${CMAKE_CURRENT_BINARY_DIR}/generated/version_config.hpp"
    @ONLY
)

target_include_directories(
    builto_core
    PUBLIC include
    PRIVATE "${CMAKE_CURRENT_BINARY_DIR}/generated"
)
target_compile_options(builto_core PRIVATE -fno-exceptions)
builto_configure_target(builto_core)
