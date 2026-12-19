# -*- coding: utf-8 -*-
"""Запуск и остановка выбранной стратегии (.bat -> winws)."""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

from PySide6.QtCore import QObject, Signal

WINWS_IMAGES = ("winws2.exe", "winws.exe")


def is_windows() -> bool:
    return sys.platform.startswith("win")


class ZapretController(QObject):
    """Управляет запуском/остановкой winws через .bat-стратегию.

    В Windows реально запускает .bat (он сам поднимает права и стартует winws).
    В других ОС работает в демо-режиме: состояние переключается, но процессы
    не стартуют (разработка/предпросмотр интерфейса).
    """

    stateChanged = Signal(bool, str)  # running, имя стратегии

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._running = False
        self._strategy = ""
        self._demo = not is_windows()

    # — свойства —
    @property
    def running(self) -> bool:
        return self._running

    @property
    def strategy(self) -> str:
        return self._strategy

    @property
    def demo_mode(self) -> bool:
        return self._demo

    # — действия —
    def start(self, strategy_name: str, bat_path: Path) -> bool:
        if self._running:
            return False
        if is_windows():
            try:
                subprocess.Popen(
                    ["cmd", "/c", "start", "", "/min", str(bat_path)],
                    cwd=str(bat_path.parent),
                    shell=False,
                )
            except OSError:
                return False
        self._running = True
        self._strategy = strategy_name
        self.stateChanged.emit(True, self._strategy)
        return True

    def stop(self) -> bool:
        if is_windows():
            for img in WINWS_IMAGES:
                subprocess.run(
                    ["taskkill", "/F", "/IM", img],
                    capture_output=True,
                    shell=False,
                )
        was = self._running
        self._running = False
        self.stateChanged.emit(False, self._strategy)
        return was

    def engine_alive(self) -> bool:
        """Жив ли процесс winws (в Windows проверяем tasklist)."""
        if not is_windows():
            return self._running
        for img in WINWS_IMAGES:
            res = subprocess.run(
                ["tasklist", "/FI", f"IMAGENAME eq {img}"],
                capture_output=True,
                shell=False,
            )
            if img.lower() in (res.stdout or b"").decode("mbcs", "ignore").lower():
                return True
        return False

    def refresh(self) -> None:
        """Синхронизировать состояние с реальностью (для таймера статуса)."""
        alive = self.engine_alive()
        if alive != self._running:
            self._running = alive
            self.stateChanged.emit(alive, self._strategy)
