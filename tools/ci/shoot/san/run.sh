#!/usr/bin/env bash
# Один заход под проверкой. run.sh asan|tsan <папка с godot> <журнал> <ключи игры...>
set -uo pipefail
kind="$1"; bin="$2"; log="$3"; shift 3
here="$(cd "$(dirname "$0")" && pwd)"
sym="$(command -v llvm-symbolizer || ls /usr/bin/llvm-symbolizer-* | sort -V | tail -1)"
export ASAN_SYMBOLIZER_PATH="$sym" TSAN_SYMBOLIZER_PATH="$sym"
export ASAN_OPTIONS=detect_leaks=0:alloc_dealloc_mismatch=0:halt_on_error=1:abort_on_error=0:exitcode=77:malloc_context_size=30:quarantine_size_mb=512:detect_odr_violation=0:detect_container_overflow=0
export UBSAN_OPTIONS=print_stacktrace=1
export TSAN_OPTIONS="halt_on_error=0:exitcode=66:history_size=5:detect_deadlocks=0:ignore_noninstrumented_modules=1:suppressions=$here/tsan.supp"
export LP_NUM_THREADS=2
xvfb-run -a -s '-screen 0 1600x720x24' timeout "${TIME:-5400}" "$bin/godot" --disable-crash-handler --rendering-method mobile \
    --render-thread separate --path game --audio-driver Dummy --resolution 640x288 -- "$@" > "$log" 2>&1
code=$?; echo "КОД ВЫХОДА $code" >> "$log"
if [[ "$kind" == tsan ]]; then
    python3 -I "$here/sift.py" "$log" > "${log%.log}_races.txt"; head -40 "${log%.log}_races.txt"
else
    grep -nE -A70 'ERROR: AddressSanitizer|runtime error|^СКРИПТ' "$log" | head -160
fi
echo "код $code"
