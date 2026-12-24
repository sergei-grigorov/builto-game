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
    # На занятой машине физика не поспевает за часами, ветер и погода тоже случайны: провал проверяется вторым заходом.
    for try in 1 2; do
        echo "== $what, заход $try"
        log="$(xvfb-run -a -s '-screen 0 1600x720x24' timeout 600 "$godot" --path "$root/game" --audio-driver Dummy --resolution 1600x720 -- "${args[@]}" 2>&1)"
        grep -E '^ +(ok|FAIL) |^итог|SCRIPT ERROR|SHADER ERROR' <<< "$log" | sort | uniq -c | sed 's/^ *1 //'
        if grep -qE 'SCRIPT ERROR|SHADER ERROR|double free|Segmentation' <<< "$log"; then
            try=2 # ошибка в коде случайной не бывает
        elif ! grep -qE 'FAIL' <<< "$log" && grep -qE '^ +ok' <<< "$log"; then
            continue 2
        fi
        grep -E 'нет действия' <<< "$log" | sort | uniq -c
        [[ "$try" == 1 ]] || break
    done
    echo "-- не прошло: $what"
    bad=1
done
exit "$bad"
