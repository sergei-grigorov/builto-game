#!/usr/bin/env python3
"""Держит версию в одном месте: файл VERSION -> проект Godot и настройки Android.

  version.py sync   записать версию из VERSION во все файлы
  version.py check  проверить, что файлы совпадают с VERSION
  version.py show   напечатать версию
"""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SEMVER = re.compile(r"(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)")


def read_version() -> tuple[int, int, int]:
    text = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    match = SEMVER.fullmatch(text)
    if match is None:
        sys.exit(f"VERSION: «{text}» не похоже на major.minor.patch")
    major, minor, patch = (int(part) for part in match.groups())
    if minor > 999 or patch > 99_999:
        sys.exit("VERSION: minor не больше 999, patch не больше 99999")
    return major, minor, patch


def android_code(version: tuple[int, int, int]) -> int:
    # minor и patch - число новшеств и исправлений с начала ветки, оба только растут: код сборки растёт, и когда patch перевалил за 999.
    major, minor, patch = version
    return major * 1_000_000 + minor * 1_000 + patch


def stamped_files(version: tuple[int, int, int]) -> dict[pathlib.Path, str]:
    """Содержимое файлов, каким оно должно быть при этой версии."""
    name = ".".join(map(str, version))
    rules = {
        ROOT / "game/project.godot": [
            (r'^config/version=".*"$', f'config/version="{name}"'),
        ],
        ROOT / "game/export_presets.cfg": [
            (r'^version/name=".*"$', f'version/name="{name}"'),
            (r"^version/code=\d+$", f"version/code={android_code(version)}"),
        ],
    }
    result = {}
    for path, replacements in rules.items():
        text = path.read_text(encoding="utf-8")
        for pattern, value in replacements:
            text, count = re.subn(pattern, value, text, flags=re.MULTILINE)
            if count == 0:
                sys.exit(f"{path.relative_to(ROOT)}: не нашёл строку {pattern}")
        result[path] = text
    return result


def main() -> None:
    command = sys.argv[1] if len(sys.argv) == 2 else ""
    version = read_version()
    if command == "show":
        print(".".join(map(str, version)))
    elif command == "sync":
        for path, text in stamped_files(version).items():
            path.write_text(text, encoding="utf-8")
    elif command == "check":
        stale = [
            str(path.relative_to(ROOT))
            for path, text in stamped_files(version).items()
            if path.read_text(encoding="utf-8") != text
        ]
        if stale:
            sys.exit(f"Версия разошлась с VERSION: {', '.join(stale)}. Запусти version.py sync")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
