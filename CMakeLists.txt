cmake_minimum_required(VERSION 3.25)

file(READ "${CMAKE_CURRENT_SOURCE_DIR}/VERSION" BUILTO_VERSION)
string(STRIP "${BUILTO_VERSION}" BUILTO_VERSION)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS VERSION)

project(builto VERSION ${BUILTO_VERSION} LANGUAGES C CXX)

option(BUILTO_BUILD_TESTS "Собирать проверки ядра" ON)
option(BUILTO_BUILD_BRIDGE "Собирать связку с Godot" OFF)
option(BUILTO_SANITIZE "Включить проверки памяти и неопределённого поведения" OFF)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
include(BuiltoTarget)
include(Dependencies)

add_subdirectory(core)

if(BUILTO_BUILD_TESTS)
    enable_testing()
    add_subdirectory(core/tests)
endif()

if(BUILTO_BUILD_BRIDGE)
    add_subdirectory(bridge)
endif()
