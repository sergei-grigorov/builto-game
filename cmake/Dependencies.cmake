# Сторонний код закреплён на точных коммитах: сборка повторяется и через год.
include(FetchContent)

if(BUILTO_BUILD_TESTS)
    set(DOCTEST_WITH_TESTS OFF CACHE INTERNAL "")
    set(DOCTEST_NO_INSTALL ON CACHE INTERNAL "")
    FetchContent_Declare(
        doctest
        GIT_REPOSITORY https://github.com/doctest/doctest.git
        GIT_TAG 1da23a3e8119ec5cce4f9388e91b065e20bf06f5 # 2.4.12
        SYSTEM
        FIND_PACKAGE_ARGS NAMES doctest
    )
    FetchContent_MakeAvailable(doctest)
endif()

if(BUILTO_BUILD_BRIDGE)
    set(GODOTCPP_SYSTEM_HEADERS ON CACHE INTERNAL "")
    # Без списка собираются все классы Godot - это десятки минут. Нужен новый класс в bridge -
    # добавь его в build_profile.json.
    set(GODOTCPP_BUILD_PROFILE "${PROJECT_SOURCE_DIR}/bridge/build_profile.json" CACHE INTERNAL "")
    FetchContent_Declare(
        godot-cpp
        GIT_REPOSITORY https://github.com/godotengine/godot-cpp.git
        GIT_TAG e83fd0904c13356ed1d4c3d09f8bb9132bdc6b77 # godot-4.5-stable
        SYSTEM
    )
    FetchContent_MakeAvailable(godot-cpp)
endif()
