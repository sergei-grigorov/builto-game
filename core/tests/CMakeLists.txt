add_executable(builto_tests main.cpp world_test.cpp structure_test.cpp song_test.cpp)
target_link_libraries(builto_tests PRIVATE builto::core doctest::doctest)
add_test(NAME builto_tests COMMAND builto_tests)
