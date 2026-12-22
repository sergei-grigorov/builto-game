# Builto

Мультяшная песочница для Android: мир из сида, свободное копание и настоящие обвалы.

| | |
| --- | --- |
| Дизайн-документ | https://claude.ai/artifact/5AxVQhhEC2y9KK3zk5SJes |
| Архитектура | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| Ветки, коммиты, версии | [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md) |
| Решения и их причины | [docs/adr](docs/adr) |
| Что изменилось | [CHANGELOG.md](CHANGELOG.md) |

## Проверить ядро

Нужны CMake 3.25+, Ninja и компилятор с C++20. Godot для этого не нужен.

```sh
cmake --preset core
cmake --build --preset core
ctest --preset core
```

APK собирает GitHub Actions, на компьютер ставить ничего не требуется.
