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
