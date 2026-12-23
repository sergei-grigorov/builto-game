add_executable(
    builto_core_tests
    main.cpp
    character/character_test.cpp
    foundation/version_test.cpp
    look/dab_texture_test.cpp
    meshing/cover_test.cpp
    meshing/rim_builder_test.cpp
    meshing/surface_nets_test.cpp
    meshing/tile_mesher_test.cpp
    soil/loose_soil_test.cpp
    terrain/tile_streamer_test.cpp
    tools/spade_test.cpp
    world/world_test.cpp
    worldgen/hills_generator_test.cpp
)
target_link_libraries(builto_core_tests PRIVATE builto::core doctest::doctest)
builto_configure_target(builto_core_tests)

add_test(NAME core COMMAND builto_core_tests)
