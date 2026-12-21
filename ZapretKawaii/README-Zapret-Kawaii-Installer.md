# Каваи-оболочка Zapret2 — тёмная тема «скрытная тёмная летучая мышка»

![Маскот тёмной темы — летучая мышка](assets/kawaii-bat.png)

![Маскот светлой темы — привидение](assets/kawaii-ghost.png)

Установщик и файлы темы для **Zapret2 v22.0.1.15** (PyQt6 / QFluentWidgets / PyInstaller,
`R:\Dev\_internal\Zapret.exe`, настройки `R:\Dev\settings\settings.json`).

Тёмная тема переделана под маскота **«скрытная тёмная летучая мышка»**: глубокий
сливово-графитовый фон, чистые контрастные поверхности, лаванда + розовый
**дозированно**, маскот-мышка со стикер-контуром в правом нижнем углу окна
(`background-image`, прозрачный SVG). Светлая тема с привидением **не меняется**:
её файлы устанавливаются только при отсутствии.

---

## Состав

```
ZapretKawaii/
  Install-ZapretKawaii.ps1        установщик (ассеты встроены here-строками)
  Install-ZapretKawaii.cmd        обёртка для запуска двойным щелчком
  README-Zapret-Kawaii-Installer.md
  assets/
    ZapretKawaii.ps1              лаунчер темы (ставится в settings\kawaii\)
    kawaii-bat.svg                маскот тёмной темы (прозрачный фон)
    kawaii-bat.png                предпросмотр маскота тёмной темы
    kawaii-bat.ico                иконка ярлыков
    kawaii-dark.json              allowlist темы: display_mode/accent_color/follow_windows_accent
    kawaii-dark.qss               тёмный QSS (мышка в углу QMainWindow/QDialog)
    kawaii-ghost.svg              маскот светлой темы (референс)
    kawaii-ghost.png              предпросмотр маскота светлой темы
    kawaii-ghost.ico              иконка ярлыков
    kawaii-light.json             референс светлой темы
    kawaii-light.qss              референс светлого QSS
```

После установки файлы темы лежат в `R:\Dev\settings\kawaii\` вместе с ярлыками
`Kawaii Dark.lnk`, `Kawaii Light.lnk`, `Kawaii QSS Test.lnk` и копиями исходников
установщика.

---

## Установка

1. **Закройте Zapret полностью** — включая иконку в трее (и winws2.exe).
   При запущенном `Zapret.exe`/`winws2.exe` установщик **откажется работать**
   (fail-closed).
2. Запустите `Install-ZapretKawaii.cmd` (или `powershell -ExecutionPolicy Bypass
   -File .\Install-ZapretKawaii.ps1`).
3. Ответьте на вопросы (при интерактивном запуске):
   - если текущая тема светлая (`display_mode=light`) — подтвердите установку
     файлов тёмной темы;
   - если в `settings.json` задан `accent_color` — подтвердите продолжение
     (установщик его **не меняет**; замену предложит лаунчер).

Параметры: `-RootDir <путь>` (по умолчанию `R:\Dev`), `-ForceLight`
(перезаписать и светлые файлы), `-NoShortcuts`, `-Quiet`.

### Что делает установщик

| Действие | Гарантия |
|---|---|
| `settings.json` | **не изменяет** — только уникальный бэкап `settings.json.bak-<timestamp>` |
| тёмные файлы (`ZapretKawaii.ps1`, `kawaii-dark.*`, `kawaii-bat.*`) | пишет всегда, перед перезаписью — уникальный `.bak` файла |
| светлые файлы (`kawaii-light.*`, `kawaii-ghost.svg`) | пишет **только если их нет** (или `-ForceLight`); существующая светлая тема сохраняется |
| `bin\`, `exe\winws2.exe`, `presets\`, `lua\`, `premium.sqlite3`, `rnkn_tyan*` | только чтение; SHA256 + LastWriteTime сверяются до и после, любое изменение — ошибка |
| запись | разрешена только в `settings\kawaii\` и `settings.json.bak-*` |
| ярлыки | `Kawaii Dark`, `Kawaii Light`, `Kawaii QSS Test` |

---

## Лаунчер `ZapretKawaii.ps1`

```
.\ZapretKawaii.ps1 -Mode Dark                    # тёмная тема + запуск GUI с QSS
.\ZapretKawaii.ps1 -Mode Dark -Accent '#B28AD6'  # явный акцент (без вопроса)
.\ZapretKawaii.ps1 -Mode Light                   # светлая (с подтверждением)
.\ZapretKawaii.ps1 -QssTest -Mode Dark           # только проверка бат-QSS
.\ZapretKawaii.ps1 -RollbackTheme                # settings.json из последнего .bak
.\ZapretKawaii.ps1 -Mode Dark -NoLaunch          # применить тему, не запуская GUI
```

Лаунчер пишет в `settings.json` **только** `display_mode`, `accent_color`,
`follow_windows_accent` (в блок `appearance`, если он есть) и всегда создаёт
уникальный `settings.json.bak-<timestamp>` перед правкой. Формат `accent_color`
проверяется: допустимы `#RGB` и `#RRGGBB`, неправильное значение не пишется.

Подтверждения (только при интерактивном запуске из консоли):
- переключение на светлую тему (`display_mode=light`) — по умолчанию «нет»;
- запись `accent_color` из файла темы — по умолчанию «да» (при явном `-Accent`
  вопросов нет).

Запуск GUI идёт с параметром Qt `-stylesheet` (каваи-QSS + маскот в углу).
Если сборка GUI строго парсит аргументы и завершается — лаунчер перезапускает
её **без** QSS и предупреждает (безопасный откат: цвета темы из `settings.json`
сохранятся).

---

## QSS: честные ограничения

`kawaii-dark.qss` — **безопасный слой поверх стандартных виджетов**,
а не гарантированная полная перекраска:

1. **QFluentWidgets** рисует многие контролы собственным движком и может
   игнорировать QSS — фирменные Fluent-контролы остаются в своей теме.
2. Если в приложении включён **Mica/Acrylic**, системный эффект перекрывает фон
   окна — фон и маскот могут быть не видны.
3. Маскот (`background-image: url("R:/Dev/settings/kawaii/kawaii-bat.svg")`,
   `background-position: right bottom`) — фоновая картинка: ничего не перекрывает,
   но на маленьких диалогах может оказаться под кнопками.

**Откат:** ярлык `Kawaii Light`, лаунчер `-RollbackTheme` (последний
`settings.json.bak-*`), либо запуск GUI без параметра `-stylesheet`.

---

## Короткий план проверки

1. **Закройте Zapret** полностью (включая трей).
2. Запустите ярлык **«Kawaii Dark»**: на вопрос про `accent_color` нажмите **Y**.
   Проверьте: глубокий тёмный фон, мышка в правом нижнем углу, лаванда/розовый
   дозированно, светлый текст читаем.
3. Закройте Zapret. Сравните `settings.json` с бэкапом: **appearance до/после** —
   `display_mode`/`accent_color` сохранились, остальные блоки на месте, ничего
   не пропало и не сбросилось.
4. Отдельно запустите ярлык **«Kawaii QSS Test»** — он проверяет именно бат-QSS
   (`kawaii-dark.qss` + `kawaii-bat.svg`) и **не меняет** `settings.json`;
   оцените читаемость текста и отсутствие обрезок.
5. **Откат**: `.\ZapretKawaii.ps1 -RollbackTheme` (последний `settings.json.bak-*`)
   — настройки вернулись к исходным.

Дополнительно можно прогнать автотест сборки `Test-ZapretKawaii.ps1`
(корень репозитория): он проверит, что каваи-оболочка ничего не сломала в ядре
DPI (`winws2.exe`), стратегиях и настройках.

---

## Светлая тема

`kawaii-light.json`, `kawaii-light.qss`, `kawaii-ghost.svg` — **референсные**
файлы привидения для свежих установок. Если светлая тема уже существует,
установщик её **не перезаписывает** (перезапись только с `-ForceLight`, с `.bak`).

## Не изменяется

`winws2.exe`, `bin\`, `presets\`, `lua\`, `premium.sqlite3`, премиум-темы
`rnkn_tyan*`, логика обхода DPI — установщик и лаунчер их не трогают.
