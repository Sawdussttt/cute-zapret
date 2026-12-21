# ZapretCuteGUI — Zapret 2 · Cute DPI Bypass

Милая настольная оболочка для обхода DPI на базе [zapret](https://github.com/bol-van/zapret)
(дистрибутив с 24 реальными стратегиями). Python 3.10+ и PySide6, Windows.

## Запуск

```bash
pip install -r requirements.txt
python main.py
```

## Возможности

* **Главное окно — дашборд**: шапка с бейджем статуса и активной стратегией,
  белые карточки «Статус», «Управление», «Автозапуск», «Навигация» и
  карточка маскота справа (фиксированная ширина, ничего не наезжает).
* **Управление**: «Запустить» / «Остановить» — равные кнопки, статус
  синхронизируется с реальным процессом winws.
* **Автозапуск**: с Windows (реестр HKCU\...\Run) и вместе с приложением.
* **Стратегии**: все 24 .bat-стратегий из папки `zapret/` с реальными
  профилями десинхронизации (разбираются из самих файлов), поиск, выбор активной.
* **Подбор стратегий**: быстрый старт под проблему (YouTube / Discord / сайты / игры).
* **Списки доменов**: просмотр, добавление, удаление, сохранение с `.bak`;
  кодировка UTF-8.
* **Маскот**: призрак из `ZapretCuteGUI/assets/` с чистым alpha-каналом,
  розовым контуром и мягкой тенью; в UI — через QPixmap
  (KeepAspectRatio, SmoothTransformation), размер ~190px.
* Иконки — только векторные SVG из `assets/icons/` (никаких □ вместо эмодзи),
  шрифт Segoe UI. Окно корректно от 1000×680 и больше.

## Структура

```
main.py                      # точка входа
ZapretCuteGUI/
├── app.py                   # запуск QApplication + тема
├── config.py                # настройки (config.json)
├── core/                    # пути, стратегии, процессы, автозапуск, списки
├── ui/
│   ├── ui_main.py           # главное окно (дашборд)
│   ├── ui_strategies.py     # раздел «Стратегии»
│   ├── ui_picker.py         # раздел «Подбор стратегий»
│   ├── ui_lists.py          # раздел «Списки доменов»
│   ├── mascot.py            # карточка маскота и пузырь
│   ├── widgets.py           # карточки, тумблеры, бейдж, плитки
│   ├── theme.py             # палитра и QSS
│   └── icons.py             # рендер SVG-иконок
├── assets/                  # ghost_512/ghost/ghost_small.png + icons/*.svg
└── zapret/                  # распакованный zapret: 24 стратегии, lists/, bin/
tools/
├── make_mascot.py           # сборка PNG маскота (alpha, контур, тень, размеры)
├── render_previews.py       # скриншоты окон + проверка обрезаний (offscreen)
└── smoke_test.py            # smoke-тест ядра
```

## Папка zapret

В комплекте — распакованный дистрибутив (см. `ZapretCuteGUI/zapret/README.txt`):
24 .bat-стратегии, `lists/` с настоящими файлами списков, `bin/` с winws2.exe.
Приложение находит папку автоматически (или через «Сменить папку zapret»).

## Разработка

```bash
.venv/bin/python tools/smoke_test.py                    # ядро: стратегии, списки, .bak
QT_QPA_PLATFORM=offscreen tools/render_previews.py      # превью в previews/
```

## Тестирование сборки (Windows)

`Test-ZapretKawaii.ps1` — проверка сборки Zapret2 (PyQt6/PyInstaller) после
каваи-оболочки: ядро winws2.exe, стратегии, тема и неизменность защищённых
файлов. Только чтение + контролируемые правки settings.json с уникальными
`.bak`. Отчёт: `settings\kawaii\test-report-<timestamp>.txt`.

```powershell
powershell -ExecutionPolicy Bypass -File .\Test-ZapretKawaii.ps1              # полный прогон
powershell -ExecutionPolicy Bypass -File .\Test-ZapretKawaii.ps1 -NoNetwork   # без обращения в сеть
powershell -ExecutionPolicy Bypass -File .\Test-ZapretKawaii.ps1 -AutoRestore # восстановить settings.json
```
