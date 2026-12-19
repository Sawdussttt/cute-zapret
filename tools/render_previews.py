# -*- coding: utf-8 -*-
"""Рендер превью всех окон и проверка, что ничего не обрезается.

Запуск (headless):  QT_QPA_PLATFORM=offscreen .venv/bin/python tools/render_previews.py
Скриншоты кладутся в previews/.
"""

from __future__ import annotations

import os
import sys
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

from PySide6.QtCore import QPoint, QRect  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
OUT = ROOT / "previews"


def check_clipping(window, name: str) -> list[str]:
    """Проверка: дети не выходят за границы окна и за границы родителя."""
    problems: list[str] = []
    outer = QRect(0, 0, window.width(), window.height())
    for child in window.findChildren(object):
        try:
            geo = child.geometry()
            visible = child.isVisible()
        except (AttributeError, RuntimeError):
            continue
        if not visible:
            continue
        # 1) в пределах окна
        try:
            pos = child.mapTo(window, QPoint(0, 0))
        except (AttributeError, RuntimeError):
            continue
        rect = QRect(pos, geo.size())
        if rect.right() > outer.right() + 1 or rect.bottom() > outer.bottom() + 1:
            cls = type(child).__name__
            text = ""
            if hasattr(child, "text"):
                try:
                    text = str(child.text())[:40]
                except Exception:  # noqa: BLE001
                    pass
            problems.append(f"{name}: {cls} '{text}' rect={rect} outside {outer}")
        # 2) в пределах родителя (ловит сжатые виджеты с переливающимся текстом)
        try:
            parent = child.parentWidget()
        except (AttributeError, RuntimeError):
            parent = None
        if parent is None or not parent.isVisible():
            continue
        if parent.isWindow():
            continue
        pgeo = parent.geometry()
        if (
            geo.right() > pgeo.width() + 1
            or geo.bottom() > pgeo.height() + 1
            or geo.x() < -1
            or geo.y() < -1
        ):
            cls = type(child).__name__
            problems.append(
                f"{name}: {cls} {geo} overflows parent {type(parent).__name__} {pgeo.size()}"
            )
    return problems


def grab(widget, path: Path) -> None:
    widget.show()
    widget.repaint()
    pm = widget.grab()
    pm.save(str(path))
    print(f"сохранён {path.relative_to(ROOT)} ({pm.width()}x{pm.height()})")


def main() -> int:
    from PySide6.QtWidgets import QApplication  # noqa: PLC0415

    from ZapretCuteGUI.ui.theme import apply_theme  # noqa: PLC0415
    from ZapretCuteGUI.ui.ui_main import MainWindow  # noqa: PLC0415

    OUT.mkdir(exist_ok=True)
    app = QApplication(sys.argv)
    apply_theme(app)

    problems: list[str] = []

    win = MainWindow()
    win.resize(1060, 720)
    grab(win, OUT / "main_1060x720.png")
    problems += check_clipping(win, "main_1060x720")

    # минимальный размер 1000x680 — ничего не должно обрезаться
    win.resize(1000, 680)
    grab(win, OUT / "main_1000x680.png")
    problems += check_clipping(win, "main_1000x680")

    # состояние «Работает»
    win.controller._running = True
    win.controller._strategy = win.settings.active_strategy
    win.controller.stateChanged.emit(True, win.controller._strategy)
    grab(win, OUT / "main_running.png")
    problems += check_clipping(win, "main_running")
    win.controller._running = False
    win.controller.stateChanged.emit(False, win.controller._strategy)

    # разделы
    win._open_strategies()
    grab(win._win_strategies, OUT / "strategies.png")
    problems += check_clipping(win._win_strategies, "strategies")

    win._open_picker()
    grab(win._win_picker, OUT / "picker.png")
    problems += check_clipping(win._win_picker, "picker")

    win._open_lists()
    grab(win._win_lists, OUT / "lists.png")
    problems += check_clipping(win._win_lists, "lists")

    if problems:
        print("\n=== ВОЗМОЖНЫЕ ОБРЕЗАНИЯ ===")
        for p in problems:
            print(" -", p)
    else:
        print("\nОбрезаний не найдено.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
