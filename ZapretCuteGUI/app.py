# -*- coding: utf-8 -*-
"""Запуск приложения."""

from __future__ import annotations

import sys

from PySide6.QtWidgets import QApplication

from ZapretCuteGUI.config import APP_NAME
from ZapretCuteGUI.ui.theme import apply_theme
from ZapretCuteGUI.ui.ui_main import MainWindow


def run() -> int:
    app = QApplication(sys.argv)
    app.setApplicationName(APP_NAME)
    apply_theme(app)

    window = MainWindow()
    window.show()
    return app.exec()


if __name__ == "__main__":
    raise SystemExit(run())
