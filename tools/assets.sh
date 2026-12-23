#!/usr/bin/env bash
# Собирает всё, что не хранится в репозитории: модели, звуки, шрифт, значки, заставку.
# Исходники открытые (CC0 и OFL), их контрольные суммы закреплены.
#   tools/assets.sh models   модели и люди (нужны python bpy, numpy, scipy)
#   tools/assets.sh audio    звуки (нужен ffmpeg)
#   tools/assets.sh pictures значки и заставка (нужны собранная связка для Linux, xvfb и Vulkan)
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
src="${ASSETS_CACHE:-$root/build/assets}"
godot="${GODOT:-godot}"
mkdir -p "$src/human" "$src/sound" "$root/game/assets"/{models,audio,icons,fonts} "$root/game/.godot"
echo 'res://native/builto.gdextension' > "$root/game/.godot/extension_list.cfg"

take() { # take <ссылка> <куда> <md5>
    [[ -f "$2" ]] || curl -fsSL -g --retry 3 -o "$2" "$1"
    echo "$3  $2" | md5sum --check --quiet -
}

screen() { # Godot с настоящей картинкой: программный Vulkan в виртуальном экране
    xvfb-run -a -s '-screen 0 1600x720x24' timeout 600 "$godot" --path "$root/game" --audio-driver Dummy --resolution 1600x720 "$@"
}

models() {
    local mh=https://raw.githubusercontent.com/makehumancommunity/makehuman/master/makehuman/data
    take "$mh/3dobjs/base.obj" "$src/human/base.obj" 89848fdd9706aa0c9d33b12361a9e407
    take "$mh/rigs/default.mhskel" "$src/human/d.mhskel" 9d422eaf2802fffe87ca61a747988e79
    take "$mh/rigs/default_weights.mhw" "$src/human/w.mhw" e02dde09e741db8c954c5a44b5383f4b
    take "$mh/targets/macrodetails/universal-male-young-averagemuscle-averageweight.target" "$src/human/t1.target" 9e75a61d0e940aa74ec695bfff9a445b
    take "$mh/targets/macrodetails/caucasian-male-young.target" "$src/human/t2.target" 7bf3a1e3c8b09e26b703d006c570a0ea
    take "$mh/targets/macrodetails/universal-female-young-averagemuscle-averageweight.target" "$src/human/f1.target" 9e75a61d0e940aa74ec695bfff9a445b
    take "$mh/targets/macrodetails/caucasian-female-young.target" "$src/human/f2.target" 1e13478fd2d1619e99c2c95b84b4c46d
    take 'https://raw.githubusercontent.com/google/fonts/main/ofl/montserrat/Montserrat%5Bwght%5D.ttf' "$root/game/assets/fonts/Montserrat.ttf" ef2306ad45ba56fcc5c30ea7d9f0ddab
    python3 "$root/tools/art/build.py" "$src/human" "$src/models"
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
    screen --script res://tools/make_icons.gd
    screen --script res://tools/make_app_icon.gd
    "$godot" --headless --path "$root/game" --import
    screen -- --auto title 7
}

"${1:?models, audio или pictures}"
