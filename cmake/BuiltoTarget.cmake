# Общие настройки компиляции для кода проекта. К сторонним библиотекам не применяются.
function(builto_configure_target target)
    target_compile_options(
        ${target}
        PRIVATE
            -Wall
            -Wextra
            -Wpedantic
            -Wshadow
            -Wconversion
            -Wsign-conversion
            -Wnon-virtual-dtor
            -Werror
    )
    set_target_properties(
        ${target}
        PROPERTIES CXX_VISIBILITY_PRESET hidden VISIBILITY_INLINES_HIDDEN ON
    )
    if(BUILTO_SANITIZE)
        target_compile_options(
            ${target}
            PRIVATE -fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer
        )
        target_link_options(${target} PUBLIC -fsanitize=address,undefined)
    endif()
endfunction()
