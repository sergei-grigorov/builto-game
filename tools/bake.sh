#!/usr/bin/env bash
# Печёт чертежи судов, сетки лодок и модели домов: на каждом телефоне они вышли бы одинаковыми. Звать после импорта проекта и перед
# выпуском пакета, когда версия уже проставлена. Без этого игра всё посчитает сама, только дольше.
#   tools/bake.sh          испечь, если код с тех пор изменился
#   tools/bake.sh --force  испечь заново
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
godot="${GODOT:-godot}"
bake() { "$godot" --headless --path "$root/game" --script res://bake/bake.gd "$@"; }

if [[ "${1:-}" != --force ]] && bake -- --check > /dev/null 2>&1; then
    echo "запечённое свежее"
    exit
fi
# Сжимаем сильнее, чем игра сжимает записи: это бывает раз на сборку.
trap 'rm -f "$root/game/override.cfg"' EXIT
printf '[compression]\n\nformats/zstd/compression_level=19\n' > "$root/game/override.cfg"
bake
