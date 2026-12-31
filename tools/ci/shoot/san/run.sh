#!/usr/bin/env bash
# Один заход под проверкой. run.sh asan|tsan <папка с godot> <журнал> <ключи игры...>
set -uo pipefail
kind="$1"; bin="$2"; log="$3"; shift 3
here="$(cd "$(dirname "$0")" && pwd)"
sym="$(command -v llvm-symbolizer || ls /usr/bin/llvm-symbolizer-* | sort -V | tail -1)"
export ASAN_SYMBOLIZER_PATH="$sym" TSAN_SYMBOLIZER_PATH="$sym"
export ASAN_OPTIONS=detect_leaks=0:alloc_dealloc_mismatch=0:halt_on_error=0:abort_on_error=0:exitcode=77:malloc_context_size=30:quarantine_size_mb=512:detect_odr_violation=0:detect_container_overflow=0
export UBSAN_OPTIONS=print_stacktrace=1
export TSAN_OPTIONS="halt_on_error=0:exitcode=66:history_size=2:memory_limit_mb=9000:detect_deadlocks=0:ignore_noninstrumented_modules=1:suppressions=$here/tsan.supp"
export LP_NUM_THREADS=2
if [[ "$kind" == tsan ]]; then
    # Проверке гонок не хватает памяти машины: добавляем подкачку и пишем, сколько занято. Кончится и она - снимаем игру сами, иначе машину гасят вместе с журналом.
    export LP_NUM_THREADS=1
    for size in 16G 8G; do
        sudo fallocate -l $size /swap-san && sudo chmod 600 /swap-san && sudo mkswap /swap-san > /dev/null && sudo swapon /swap-san && break
        sudo rm -f /swap-san
    done
    swapon --show; df -h / | tail -1
    (
        while sleep 10; do
            pid="$(pgrep -f "^$bin/godot" | head -1)"
            line="ПАМЯТЬ $(date +%T) $(free -m | awk 'NR==2{printf "занято %d, свободно %d", $3, $7} NR==3{printf ", подкачка %d из %d", $3, $2}'), игра $(($(awk '/VmRSS/{print $2}' "/proc/${pid:-0}/status" 2>/dev/null || echo 0) / 1024)) МБ"
            echo "$line"; echo "$line" >> "$log"
            read -r free swap < <(free -m | awk 'NR==2{a=$7} NR==3{b=$4} END{print a, b}')
            if ((free < 500 && swap < 500)) && [[ -n "$pid" ]]; then echo "ПАМЯТЬ КОНЧИЛАСЬ, снимаю игру" | tee -a "$log"; kill -9 "$pid"; fi
        done
    ) &
    trap 'kill $! 2>/dev/null' EXIT
fi
# Падение, о котором проверка не доложила, оставляет слепок: отладчик ставят до игры, следы снимают после.
export GODOT="$bin/godot"
python3 -c 'import sys; sys.path.insert(0, "tools/ci"); import check; check.cores_on()'
sudo prlimit --pid $$ --core=unlimited:unlimited
export ASAN_OPTIONS="$ASAN_OPTIONS:disable_coredump=0"
shoot=""
if [[ "${1:-}" == --shoot ]]; then
    # Съёмочный сценарий: живая игра ждёт приказа в LIVE_DIR, как в check.py shoot.
    shoot="$2"; set -- --auto live 7
    export LIVE_DIR=/tmp/live_san; mkdir -p "$LIVE_DIR" /tmp/shots
    cp -r tools/ci/shoot/*.gd /tmp/
    (
        ready() { for _ in $(seq "$1"); do [[ -e "$LIVE_DIR/done" ]] && { sleep 0.3; rm "$LIVE_DIR/done"; return 0; }; sleep 1; done; return 1; }
        order() { echo "$1" > "$LIVE_DIR/cmd.new"; mv "$LIVE_DIR/cmd.new" "$LIVE_DIR/cmd"; }
        ready 3000 || { echo "ИГРА НЕ ПОДНЯЛАСЬ" >> "$log"; exit; }
        order "run /tmp/$shoot.gd"
        ready 2100 && echo "СЦЕНАРИЙ ДОШЁЛ $shoot" >> "$log" || echo "СЦЕНАРИЙ НЕ ДОШЁЛ $shoot" >> "$log"
        order quit
    ) &
fi
xvfb-run -a -s '-screen 0 1600x720x24' timeout "${TIME:-5400}" "$bin/godot" --disable-crash-handler --rendering-method mobile \
    --render-thread separate --path game --audio-driver Dummy --resolution 640x288 -- "$@" >> "$log" 2>&1
code=$?; echo "КОД ВЫХОДА $code" >> "$log"
python3 -c 'import sys; sys.path.insert(0, "tools/ci"); import check; check.read_cores(*sys.argv[1:])' "$(dirname "$log")" "$(basename "${log%.log}")"
if [[ "$kind" == tsan ]]; then
    python3 -I "$here/sift.py" "$log" > "${log%.log}_races.txt"; head -40 "${log%.log}_races.txt"
else
    grep -nE -A70 'ERROR: AddressSanitizer|runtime error|^СКРИПТ' "$log" | head -160
fi
echo "код $code"
