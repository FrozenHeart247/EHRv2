# Extensive Health Rework Evolved V2

Два мода для Project Zomboid 42.23 в одной публикации:

| Мод | id | Что это |
|---|---|---|
| Extensive Health Rework Evolved V2 | `ExtensiveHealthReworkV2` | Основной мод |
| Indoor Climate V2 | `IndoorClimateV2` | Необязательный аддон: температура в помещениях. Требует основной мод |

Сейчас это каркас: моды загружаются и связываются, игровых механик ещё нет. Устройство и этапы описаны в [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Проверки

Нужны установленная игра и JDK 17 или новее. Папка игры находится через Steam, другую можно задать переменной `PZ_HOME`. Игра только читается.

Тесты на Lua-машине игры, несколько секунд:

```powershell
.\tools\test.cmd
```

Только файлы, в имени которых есть `air`:

```powershell
.\tools\test.cmd air
```

Три настоящих выделенных сервера сразу, чуть больше минуты и до 6 ГБ памяти:

```powershell
.\tools\server-check.cmd
```

Серверы работают только на этом компьютере, без Steam и UPnP. Данные лежат в `.build/server`, твои сейвы и настройки не затрагиваются.
