#!/usr/bin/env bash
# Подменить движок своим, собранным другим запуском. mine.sh <запуск> <имя файла-артефакта>: внутри godot-san.tar.zst или сам godot.
set -euo pipefail
gh run download "$1" -R "$GITHUB_REPOSITORY" -n "$2" -D /tmp/mine
cd /tmp/mine
for f in *.tar.zst; do [[ -f "$f" ]] && tar x --zstd -f "$f" && rm "$f"; done
bin="$(find . -type f -name 'godot*' -size +20M | head -1)"
[[ -n "$bin" ]] || { echo "движка в «$2» нет"; ls -laR; exit 1; }
echo "БЫЛ $("$HOME/godot/godot" --version) $(sha256sum < "$HOME/godot/godot" | cut -c1-16)"
install -m 755 "$bin" "$HOME/godot/godot"
echo "СТАЛ $("$HOME/godot/godot" --version) $(sha256sum < "$HOME/godot/godot" | cut -c1-16)"
