#!/usr/bin/env bash
# Пакет для телефона из готовой, уже испечённой игры. package.sh <запуск с шаблоном или «-»> <имя артефакта> [sha512 нашей библиотеки движка]
# «-» - официальный шаблон. Ключ отладочный, он и так лежит в репозитории: с ним пакет встаёт поверх прежних.
# Любая проверка внизу не сошлась - заход красный, а пакета в артефакте нет.
set -euo pipefail

readonly CERT=7c98e0e6de297835c5e84431b6af770b712c4d842bd5869bcc56847d08cff9f4 # им подписана 2.271.546
readonly BAKED=132
from="${1:?запуск или -}"; name="${2:-}"; want="${3:-}"
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$root/platform/android/debug.keystore" GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android

tools/ci/install_godot.sh "$HOME/godot"
godot="$HOME/godot/godot"
templates="$HOME/.local/share/godot/export_templates/4.7.2.stable"
lib=lib/arm64-v8a/libgodot_android.so
if [[ "$from" != - ]]; then
    gh run download "$from" -R "$GITHUB_REPOSITORY" -n "$name" -D /tmp/template
    tar x -C /tmp/template --zstd -f /tmp/template/godot-san.tar.zst
    ours="$(find /tmp/template -name android_release.apk | head -1)"
    [[ -n "$ours" ]] || { echo "шаблона в «$name» нет"; find /tmp/template | head; exit 1; }
    [[ -f "$templates/android_release.official.apk" ]] || cp "$templates/android_release.apk" "$templates/android_release.official.apk"
    cp "$ours" "$templates/android_release.apk"
fi
engine="$(unzip -p "$templates/android_release.apk" "$lib" | sha512sum | cut -d' ' -f1)"
echo "ШАБЛОН ${from} ${name}: движок ${engine}"
[[ -z "$want" || "$engine" == "$want" ]] || { echo "НЕ СОШЛОСЬ: ждали движок $want"; exit 1; }

cmake --preset bridge-android-release > /tmp/bridge.log 2>&1 && cmake --build --preset bridge-android-release >> /tmp/bridge.log 2>&1 || { tail -40 /tmp/bridge.log; exit 1; }
ls -l game/native/bin

version="$(tr -d '[:space:]' < VERSION)"
python3 tools/version.py check
out=/tmp/package; mkdir -p "$out"
apk="$out/Builto-$version.apk"
timeout 1200 "$godot" --headless --path game --export-release Android "$apk" > /tmp/export.log 2>&1 || { tail -40 /tmp/export.log; exit 1; }
grep -aE '^ERROR|SCRIPT ERROR|failed' /tmp/export.log | sort | uniq -c | head || true
[[ -s "$apk" ]] || { echo "пакета нет"; tail -40 /tmp/export.log; exit 1; }

bad=0
same() { if [[ "$2" == "$3" ]]; then echo "СОШЛОСЬ $1: $2"; else echo "НЕ СОШЛОСЬ $1: $2, ждали $3"; bad=1; fi; }
tools="$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 | sort -V | tail -1)"
same "испечённых файлов" "$(unzip -l "$apk" | grep -c assets/baked)" "$BAKED"
same "поток отрисовки" "$(python3 -I - "$apk" <<'P'
import struct, sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
b = z.read(next(n for n in z.namelist() if n.endswith("project.binary")))
assert b[:4] == b"ECFG"
i, got = 8, "нет"
for _ in range(struct.unpack_from("<I", b, 4)[0]):
    n = struct.unpack_from("<I", b, i)[0]
    k = b[i + 4:i + 4 + n].decode()
    i += 4 + n
    n = struct.unpack_from("<I", b, i)[0]
    d = b[i + 4:i + 4 + n]
    i += 4 + n
    if k == "rendering/driver/threads/thread_model.android":
        got = struct.unpack_from("<II", d)[1]
print(got)
P
)" 2
same "версия" "$("$tools/aapt2" dump badging "$apk" | sed -nE "s/^package:.* versionName='([^']*)'.*/\1/p")" "$version"
same "имя пакета" "$("$tools/aapt2" dump badging "$apk" | sed -nE "s/^package: name='([^']*)'.*/\1/p")" studio.maxchill.builto
"$tools/apksigner" verify --print-certs "$apk" > /tmp/certs.txt || { cat /tmp/certs.txt; bad=1; }
same "подпись" "$(sed -nE 's/^.*certificate SHA-256 digest: ([0-9a-f]+).*/\1/p' /tmp/certs.txt | sort -u)" "$CERT"
same "движок в пакете" "$(unzip -p "$apk" "$lib" | sha512sum | cut -d' ' -f1)" "$engine"
same "связка в пакете" "$(unzip -p "$apk" lib/arm64-v8a/libbuilto.android.template_release.arm64.so | sha512sum | cut -d' ' -f1)" "$(find game/native/bin -name 'libbuilto.android.template_release.arm64.so' -exec sha512sum {} + | cut -d' ' -f1)"
if "$tools/zipalign" -c -P 16 4 "$apk" > /dev/null; then echo "СОШЛОСЬ выравнивание: 16 КБ"; else echo "НЕ СОШЛОСЬ выравнивание"; bad=1; fi
unzip -l "$apk" | grep -E ' (tests|tools|bake)/|assets/(tests|tools|bake)/' | head -3 && { echo "НЕ СОШЛОСЬ: в пакет попали проверки"; bad=1; } || true
((bad == 0)) || { rm -f "$out"/*; echo "ПАКЕТ НЕ ГОДЕН"; exit 1; }
(cd "$out" && rm -f -- *.idsig && ls -l && sha512sum -- *.apk)
