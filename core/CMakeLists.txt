add_library(builto_core STATIC src/noise.cpp src/generator.cpp src/world.cpp src/structure.cpp src/hull.cpp src/thin.cpp src/relief.cpp src/neat.cpp src/song.cpp)
add_library(builto::core ALIAS builto_core)
target_include_directories(builto_core PUBLIC include)
builto_configure_target(builto_core)
