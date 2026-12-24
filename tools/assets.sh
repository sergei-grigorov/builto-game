#!/usr/bin/env bash
# Собирает всё, что не хранится в репозитории: модели, картинки, звуки, шрифт, значки, заставку.
# Звуки и шрифт открытые (CC0 и OFL), их контрольные суммы закреплены. Остальное строит код из tools/art.
#   tools/assets.sh models   модели, картинки мира и интерфейса (нужны python bpy, numpy, scipy, scikit-image, opencv, cairocffi, fonttools, brotli)
#   tools/assets.sh audio    звуки (нужен ffmpeg)
#   tools/assets.sh pictures значки и заставка (нужны собранная связка для Linux, xvfb и Vulkan)
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
src="${ASSETS_CACHE:-$root/build/assets}"
godot="${GODOT:-godot}"
mkdir -p "$src/models" "$src/sound" "$root/game/assets"/{models,audio,icons,fonts,tex,ui} "$root/game/.godot"
echo 'res://native/builto.gdextension' > "$root/game/.godot/extension_list.cfg"

take() { # take <ссылка> <куда> <md5>
    [[ -f "$2" ]] || curl -fsSL -g --retry 3 -o "$2" "$1"
    echo "$3  $2" | md5sum --check --quiet -
}

screen() { # Godot с настоящей картинкой: программный Vulkan в виртуальном экране
    xvfb-run -a -s '-screen 0 1600x720x24' timeout 600 "$godot" --path "$root/game" --audio-driver Dummy --resolution 1600x720 "$@"
}

models() {
    take 'https://raw.githubusercontent.com/google/fonts/main/ofl/montserrat/Montserrat%5Bwght%5D.ttf' "$root/game/assets/fonts/Montserrat.ttf" ef2306ad45ba56fcc5c30ea7d9f0ddab
    take 'https://registry.npmjs.org/@fontsource/monocraft/-/monocraft-5.2.2.tgz' "$src/monocraft.tgz" 8e8985481773b49b2bdbefb24342a5c5
    mkdir -p "$src/monocraft"
    tar -xzf "$src/monocraft.tgz" -C "$src/monocraft" --strip-components=1
    python3 "$root/tools/art/font.py" "$src/monocraft" "$root/game/assets/fonts"
    python3 "$root/tools/art/build.py" "$src/models"
    python3 "$root/tools/art/paint.py" "$root/game/assets/tex"
    python3 "$root/tools/art/ground.py" "$root/art/pictures" "$root/game/assets/tex"
    python3 "$root/tools/art/ui.py" "$root/art/pictures" "$root/game/assets/ui"
    python3 "$root/tools/tex_import.py" "$root/game"
    "$godot" --headless --path "$root/game" --script res://tools/import_models.gd -- "$src/models"
}

audio() {
    local oga=https://opengameart.org/sites/default/files file sum
    while read -r file sum; do
        take "$oga/$file" "$src/sound/$(basename "$file")" "$sum"
        [[ "$file" != *.zip ]] || unzip -q -o "$src/sound/$(basename "$file")" -d "$src/sound/x_$(basename "$file" .zip)"
    done < "$root/tools/audio/sources.txt"
    python3 "$root/tools/audio/build.py" "$src/sound" "$root/game/assets/audio"
}

pictures() {
    "$godot" --headless --path "$root/game" --import # Без него движок не знает классов игры.
    screen --script res://tools/make_far.gd
    python3 "$root/tools/tex_import.py" "$root/game"
    screen --script res://tools/make_icons.gd
    screen --script res://tools/make_app_icon.gd
    "$godot" --headless --path "$root/game" --import
    screen -- --auto title 7
    cp "$root/game/assets/title.jpg" "$src/title.jpg"
    python3 -c 'import cv2, sys; cv2.imwrite(sys.argv[2], cv2.resize(cv2.imread(sys.argv[1]), (1600, 720), interpolation=cv2.INTER_AREA))' "$src/title.jpg" "$root/game/assets/splash.png"
}

"${1:?models, audio или pictures}"
