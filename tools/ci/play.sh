#!/usr/bin/env bash
# Автопрогоны: игра сама проходит сценарии и сверяет, что вышло. play.sh <сценарий>...
set -uo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-godot}"
export BUILTO_LIGHT=1 # картинку никто не смотрит: рисуем мельче и без теней, чтобы успевала физика
bad=0
for what in "$@"; do
    args=(--auto "$what" 7)
    [[ "$what" != menu ]] || args=(--menu)
    echo "== $what"
    log="$(xvfb-run -a -s '-screen 0 1600x720x24' timeout 600 "$godot" --path "$root/game" --audio-driver Dummy --resolution 1600x720 -- "${args[@]}" 2>&1)"
    grep -E '^ +(ok|FAIL) |^итог|SCRIPT ERROR|SHADER ERROR' <<< "$log" | sort | uniq -c | sed 's/^ *1 //'
    if grep -qE 'FAIL|SCRIPT ERROR|SHADER ERROR|double free|Segmentation' <<< "$log" || ! grep -qE '^ +ok' <<< "$log"; then
        echo "-- не прошло: $what"
        bad=1
    fi
done
exit "$bad"
