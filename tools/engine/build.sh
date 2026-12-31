#!/usr/bin/env bash
# Собирает Godot 4.7.2 с нашими заплатками. Ключи - как у официальной сборки, без проверочных (asan, tsan): шаблон обычный, выпускной.
#   threads.patch  ошибки движка, из-за которых рабочие потоки портят память
#   tiles.patch    видеочип телефона не возит между плиткой и памятью цвет и глубину, которых никто не прочтёт
#   parse.patch    разобранный код игры движок держал в памяти весь сразу, больше гигабайта: на запуске её не хватало
#   lambda.patch   поручение (лямбда) удалённого узла числилось годным и читало освобождённую память
#   build.sh android <куда> [android_release.apk]  шаблон выпуска для arm64; без третьего официальный скачает сам
#   build.sh linux <куда>                          редактор, им гоняют прогоны
#   build.sh plain <куда>                          он же без заплатки, для сравнения
# Для android нужны ANDROID_HOME и JDK 17; NDK 29.0.14206865 доставит сборка движка.
set -euo pipefail

kind="${1:?android, linux или plain}"
mkdir -p "${2:?куда положить}"
to="$(cd "$2" && pwd)"
apk="${3:-}"
[[ -z "$apk" ]] || apk="$(realpath -e "$apk")"
here="$(cd "$(dirname "$0")" && pwd)"
readonly HASH=ed1daf0bf001b61586d9930840f2f1394092c079
readonly NDK=29.0.14206865
readonly TEMPLATES_SHA512="ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
git clone -q --depth 1 --branch 4.7.2-stable https://github.com/godotengine/godot "$work/godot"
cd "$work/godot"
[[ "$(git rev-parse HEAD)" == "$HASH" ]] || { echo "не тот исходник"; exit 1; }
[[ "$kind" == plain ]] || git apply --verbose "$here/threads.patch" "$here/tiles.patch" "$here/parse.patch" "$here/lambda.patch"
sed -i 's/"-g2"/"-g1"/' SConstruct # имён и строк для следов хватит, на сам код не влияет

command -v scons > /dev/null || pip install -q scons
export GODOT_VERSION_STATUS=stable BUILD_NAME=builto
[[ "$kind" != plain ]] || export BUILD_NAME=plain
flags=(-j"$(nproc)" production=yes debug_symbols=yes progress=no redirect_build_objects=no)
case "$kind" in
    linux | plain)
        # Без LTO, чтобы не ждать: официальная с ним, поэтому сравнивать надо эти две между собой.
        scons "${flags[@]}" platform=linuxbsd arch=x86_64 target=editor lto=none
        cp bin/godot.linuxbsd.editor.x86_64 "$to/godot"
        "$to/godot" --version
        ;;
    android)
        python3 misc/scripts/install_swappy_android.py # без неё кадры на телефоне идут неровно
        [[ -f thirdparty/swappy-frame-pacing/arm64-v8a/libswappy_static.a ]] || { echo "нет Swappy"; exit 1; }
        scons "${flags[@]}" platform=android arch=arm64 target=template_release
        so=platform/android/java/lib/libs/release/arm64-v8a/libgodot_android.so
        cp "$so" "$to/libgodot_android.names.so" # с именами: по ней читают следы падений
        "$(ls "$ANDROID_HOME/ndk/$NDK"/toolchains/llvm/prebuilt/*/bin/llvm-strip)" --strip-unneeded -o "$to/libgodot_android.so" "$so"
        if [[ -z "$apk" ]]; then
            curl -fsSL --retry 3 -o "$work/t.tpz" https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz
            sha512sum --check --quiet - <<< "$TEMPLATES_SHA512  $work/t.tpz"
            unzip -q -j "$work/t.tpz" templates/android_release.apk -d "$work"
            apk="$work/android_release.apk"
        fi
        python3 "$here/swap.py" "$apk" "$to/libgodot_android.so" "$to/android_release.apk"
        ;;
    *)
        echo "не знаю вида $kind"
        exit 1
        ;;
esac
ls -l "$to"
(cd "$to" && sha512sum ./*)
