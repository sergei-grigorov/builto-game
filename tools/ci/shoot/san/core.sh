#!/usr/bin/env bash
# Ядро с той же проверкой, что и движок, на место обычного. Звать из корня игры. core.sh asan|tsan
set -euo pipefail
kind="${1:?asan или tsan}"
san=$([[ "$kind" == asan ]] && echo address,undefined || echo thread)
recover=""; [[ "$kind" == asan ]] && recover=" -fsanitize-recover=address"
cmake -S . -B "build/bridge-$kind" -G Ninja -DCMAKE_BUILD_TYPE=Debug -DBUILTO_BUILD_TESTS=OFF -DBUILTO_BUILD_BRIDGE=ON \
    -DGODOTCPP_TARGET=template_debug -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ \
    -DCMAKE_CXX_FLAGS="-w -O2 -g1 -fno-omit-frame-pointer -fsanitize=$san$recover" -DCMAKE_SHARED_LINKER_FLAGS="-fsanitize=$san"
cmake --build "build/bridge-$kind"
nm -D game/native/bin/libbuilto.linux.template_debug.x86_64.so | grep -cE '__(asan|tsan)_' # ноль - проверки в ядре нет
