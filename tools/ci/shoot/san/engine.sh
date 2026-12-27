#!/usr/bin/env bash
# Собирает Godot 4.7.2 с проверкой. engine.sh asan|tsan <куда положить godot>
set -euo pipefail
kind="${1:?asan или tsan}"; to="${2:?куда}"
readonly HASH=ed1daf0bf001b61586d9930840f2f1394092c079
[[ -x "$to/godot" ]] && { "$to/godot" --version; exit; }
work="$(mktemp -d)"
git clone -q --depth 1 --branch 4.7.2-stable https://github.com/godotengine/godot "$work/godot"
cd "$work/godot"
[[ "$(git rev-parse HEAD)" == "$HASH" ]] || { echo "не тот исходник: $(git rev-parse HEAD)"; exit 1; }
sed -i 's/"-g2"/"-g1"/' SConstruct # строк и имён хватит, а места втрое меньше
# С этим ключом проверка отказывается открывать связку ядра и сразу выходит с кодом 66.
sed -i 's/^#define GODOT_DLOPEN_MODE .*/#define GODOT_DLOPEN_MODE RTLD_NOW/' drivers/unix/os_unix.cpp
[[ "$(grep -c '^#define GODOT_DLOPEN_MODE RTLD_NOW$' drivers/unix/os_unix.cpp)" -ge 1 ]] || { echo "ключ открытия связки не нашёлся"; exit 1; }
if [[ "$kind" == asan ]]; then
    # В отчёте об ошибке памяти видны только функции движка. Допишем, какая строка игры его звала.
    cat >> main/main.cpp <<'CPP'

#include "core/object/script_backtrace.h"
#include "core/object/script_language.h"
extern "C" __attribute__((visibility("default"), used, no_sanitize("address"))) void __asan_on_error() {
	static thread_local bool inside = false;
	if (inside) {
		return;
	}
	inside = true;
	for (const Ref<ScriptBacktrace> &b : ScriptServer::capture_script_backtraces(false)) {
		if (b.is_valid() && !b->is_empty()) {
			fprintf(stderr, "СКРИПТ:\n%s\n", b->format(4).utf8().get_data());
		}
	}
	fflush(stderr);
}
CPP
fi
# Заслонам не хватает четырёх байт запаса за последней вершиной: библиотека лучей пробует их прочесть, и проверка обрывает заход там,
# не дойдя до игры. Число вершин от лишнего числа не меняется.
sed -i 's/xformed_vertices\.resize(3 \* vertices_size + 3);/xformed_vertices.resize(3 * vertices_size + 4);/' modules/raycast/raycast_occlusion_cull.cpp
grep -q 'vertices_size + 4);' modules/raycast/raycast_occlusion_cull.cpp || { echo "запас заслонов не нашёлся"; exit 1; }
pip install -q scons
recover=""; [[ "$kind" == asan ]] && recover=" -fsanitize-recover=address" # не обрывать заход на первой находке
# Не редактор, а отладочный шаблон: ему хватает готового проекта, а собирать вдвое меньше.
scons -j"$(nproc)" platform=linuxbsd arch=x86_64 target=template_debug use_llvm=yes linker=lld use_static_cpp=no \
    "use_$kind=yes" debug_symbols=yes optimize=speed lto=none disable_path_overrides=no engine_update_check=no \
    "ccflags=-fno-omit-frame-pointer$recover" progress=no
mkdir -p "$to"
mv bin/godot.linuxbsd.template_debug.x86_64.llvm.san "$to/godot"
cd /; rm -rf "$work"
"$to/godot" --version; ls -la "$to"
