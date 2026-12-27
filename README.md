# Builto

Песочница от первого лица для Android. Мир бесконечный и строится из сида, всё в нём сделано руками: дерево падает и распиливается, дом стоит, пока его держат стены, корабль плывёт, пока внутри есть воздух.

- `core/` - ядро на C++20: рельеф, пещеры, копка, вода, прочность построек, объём корпуса. Не зависит от движка, проверяется отдельно.
- `bridge/` - связка ядра с Godot (GDExtension).
- `game/` - игра на Godot 4.7: `src/world` мир, `src/build` постройки, огонь, суда, `src/player` игрок, `src/life` звери и деревни, `src/ui` интерфейс, `src/defs` предметы и рецепты.
- `game/tests/` - автопрогоны: игра сама проходит сценарии и сверяет, что вышло.
- `tools/` - модели, звуки, значки, версия, CI.
- `docs/` - как всё устроено и чьи исходники использованы.

## Собрать

Модели, звуки и значки в репозитории не лежат: их собирает `tools/assets.sh` из открытых исходников.

```bash
cmake --preset bridge-linux && cmake --build --preset bridge-linux
pip install bpy==5.3.1 numpy scipy
tools/assets.sh models && tools/assets.sh audio && tools/assets.sh pictures
godot --path game
```

APK: `ANDROID_NDK_ROOT=... cmake --preset bridge-android-release && cmake --build --preset bridge-android-release`, `tools/bake.sh` - он считает чертежи судов и модели домов заранее, без него их будет считать телефон, - затем `godot --headless --path game --export-release Android out.apk`. На GitHub это делает `.github/workflows/ci.yml`.

## Проверить

```bash
cmake --preset core && cmake --build --preset core && ctest --preset core
tools/ci/play.sh start build dig sail misc life save ui menu
```

## Ветки и версии

`release` - то, что выпущено, `develop` - следующая версия, работа идёт в ветках от `develop`. Версия хранится в файле `VERSION`, по остальным файлам её разносит `tools/version.py sync`.

## Лицензия

Все права защищены. Код открыт для просмотра; любое использование, копирование, изменение, сборка и запуск — только с письменного разрешения автора. См. [LICENSE](LICENSE).
