# -*- coding: utf-8 -*-
"""Конфигурация приложения: пути, настройки, сохраняемое состояние."""

from __future__ import annotations

import json
from pathlib import Path

APP_NAME = "ZapretCuteGUI"
WINDOW_TITLE = "Zapret 2 — Cute DPI Bypass"

DEFAULTS: dict = {
    "zapret_dir": "",              # папка zapret; пусто = авто-поиск
    "active_strategy": "general (ALT)",
    "autostart_windows": False,    # автозапуск с Windows
    "autostart_protection": False,  # запускать защиту вместе с приложением
    "window_geometry": "",
}


def package_dir() -> Path:
    """Папка пакета ZapretCuteGUI/."""
    return Path(__file__).resolve().parent


def project_root() -> Path:
    """Корень проекта (рядом с main.py)."""
    return package_dir().parent


def assets_dir() -> Path:
    return package_dir() / "assets"


def icons_dir() -> Path:
    return assets_dir() / "icons"


def settings_file() -> Path:
    return project_root() / "config.json"


class Settings:
    """Простые настройки в JSON рядом с приложением (portable-режим)."""

    def __init__(self) -> None:
        self._data: dict = dict(DEFAULTS)
        self.load()

    def load(self) -> None:
        path = settings_file()
        try:
            raw = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(raw, dict):
                self._data.update(raw)
        except (OSError, ValueError):
            pass

    def save(self) -> None:
        path = settings_file()
        try:
            path.write_text(
                json.dumps(self._data, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )
        except OSError:
            pass

    def get(self, key: str, default=None):
        return self._data.get(key, DEFAULTS.get(key, default))

    def set(self, key: str, value, *, persist: bool = True) -> None:
        self._data[key] = value
        if persist:
            self.save()

    # — удобные поля —
    @property
    def zapret_dir(self) -> str:
        return str(self.get("zapret_dir") or "")

    @zapret_dir.setter
    def zapret_dir(self, value: str) -> None:
        self.set("zapret_dir", value)

    @property
    def active_strategy(self) -> str:
        return str(self.get("active_strategy") or "")

    @active_strategy.setter
    def active_strategy(self, value: str) -> None:
        self.set("active_strategy", value)

    @property
    def autostart_windows(self) -> bool:
        return bool(self.get("autostart_windows"))

    @autostart_windows.setter
    def autostart_windows(self, value: bool) -> None:
        self.set("autostart_windows", value)

    @property
    def autostart_protection(self) -> bool:
        return bool(self.get("autostart_protection"))

    @autostart_protection.setter
    def autostart_protection(self, value: bool) -> None:
        self.set("autostart_protection", value)
