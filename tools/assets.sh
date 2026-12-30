#!/usr/bin/env bash
# Собирает всё, что не хранится в репозитории: модели, картинки, звуки, шрифт, значки, заставку.
# Звуки и шрифт открытые (CC0 и OFL), их контрольные суммы закреплены. Остальное строит код из tools/art.
#   tools/assets.sh models   модели, картинки мира и интерфейса (нужны python bpy, numpy, scipy, scikit-image, opencv, cairocffi, fonttools, brotli)
#   tools/assets.sh fonts    только шрифты (модели собирают и их; нужны fonttools, brotli)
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

fonts() { # шрифты зависят от переводов: в них только те иероглифы, что есть в игре
    local k pack sum
    take 'https://registry.npmjs.org/@fontsource/monocraft/-/monocraft-5.2.2.tgz' "$src/monocraft.tgz" 8e8985481773b49b2bdbefb24342a5c5
    while read -r k pack sum; do
        take "https://registry.npmjs.org/@fontsource/fusion-pixel-12px-proportional-$pack/-/fusion-pixel-12px-proportional-$pack-5.3.1.tgz" "$src/cjk-$k.tgz" "$sum"
    done <<< 'zh sc ef9a73c822aeab19d2cb08a64b02c113
ja jp af265c4a7cd638815e827ccb52704a1f
ko kr 423e65caf423934afbc585372dc79b82'
    for k in monocraft cjk-zh cjk-ja cjk-ko; do
        mkdir -p "$src/$k"
        tar -xzf "$src/$k.tgz" -C "$src/$k" --strip-components=1
    done
    python3 "$root/tools/art/font.py" "$src" "$root/game/assets/fonts" "$root/game/lang"
}

models() {
    take 'https://raw.githubusercontent.com/google/fonts/main/ofl/montserrat/Montserrat%5Bwght%5D.ttf' "$root/game/assets/fonts/Montserrat.ttf" ef2306ad45ba56fcc5c30ea7d9f0ddab
    fonts
    python3 "$root/tools/art/build.py" "$src/models"
    python3 "$root/tools/art/paint.py" "$root/game/assets/tex"
    python3 "$root/tools/art/ground.py" "$root/art/pictures" "$root/game/assets/tex"
    python3 "$root/tools/art/ui.py" "$root/art/pictures" "$root/game/assets/ui"
    python3 "$root/tools/tex_import.py" "$root/game"
    "$godot" --headless --path "$root/game" --script res://tools/import_models.gd -- "$src/models"
}

audio() {
    local url sum file
    # Записей больше двухсот, поэтому качаем по восемь сразу; кусок, который не докачался, на место не встаёт.
    while read -r url sum; do
        [[ -f "$src/sound/$(basename "$url")" ]] || printf '%s\n%s\n' "$url" "$src/sound/$(basename "$url")"
    done < "$root/tools/audio/sources.txt" | tr '\n' '\0' | xargs -0 -r -n 2 -P 8 sh -c 'curl -fsSL -g --retry 5 --retry-all-errors -o "$2.part" "$1" && mv "$2.part" "$2"' -
    while read -r url sum; do
        file="$src/sound/$(basename "$url")"
        take "$url" "$file" "$sum"
        [[ "$file" != *.zip ]] || unzip -q -o "$file" -d "$src/sound/x_$(basename "$file" .zip)"
    done < "$root/tools/audio/sources.txt"
    python3 "$root/tools/audio/build.py" "$src/sound" "$root/game/assets/audio"
}

pictures() {
    "$godot" --headless --path "$root/game" --import # Без него движок не знает классов игры.
    screen --script res://tools/make_far.gd
    python3 "$root/tools/tex_import.py" "$root/game"
    screen --script res://tools/make_icons.gd
    screen --script res://tools/make_app_icon.gd
    screen --script res://tools/make_studio.gd
    "$godot" --headless --path "$root/game" --import
    screen -- --auto title 7
    cp "$root/game/assets/title.jpg" "$src/title.jpg"
    python3 -c 'import cv2, sys; cv2.imwrite(sys.argv[2], cv2.resize(cv2.imread(sys.argv[1]), (1600, 720), interpolation=cv2.INTER_AREA))' "$src/title.jpg" "$root/game/assets/splash.png"
}

"${1:?models, fonts, audio или pictures}"
