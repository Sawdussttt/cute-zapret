# -*- coding: utf-8 -*-
"""Автозапуск приложения с Windows (реестр HKCU\\...\\Run)."""

from __future__ import annotations

import sys
from pathlib import Path

RUN_KEY = r"Software\Microsoft\Windows\CurrentVersion\Run"
VALUE_NAME = "ZapretCuteGUI"


def is_windows() -> bool:
    return sys.platform.startswith("win")


def _startup_command() -> str:
    """Команда для автозапуска: exe или pythonw + main.py."""
    if getattr(sys, "frozen", False):  # PyInstaller и т.п.
        return f'"{sys.executable}"'
    script = Path(sys.argv[0]).resolve()
    if script.name in {"python", "pythonw", "python.exe", "pythonw.exe"}:
        script = Path(__file__).resolve().parent.parent / "main.py"
    exe = sys.executable
    if exe.lower().endswith("python.exe"):
        exe = exe[:-10] + "pythonw.exe"
    return f'"{exe}" "{script}"'


def set_autostart(enabled: bool) -> tuple[bool, str]:
    """Включить/выключить автозапуск. Возвращает (успех, сообщение)."""
    if not is_windows():
        # Вне Windows настройка сохраняется, но применяется только в Windows.
        return True, "Автозапуск будет применён при запуске в Windows"
    try:
        import winreg  # noqa: PLC0415 — только Windows

        with winreg.OpenKey(
            winreg.HKEY_CURRENT_USER, RUN_KEY, 0, winreg.KEY_SET_VALUE
        ) as key:
            if enabled:
                winreg.SetValueEx(
                    key, VALUE_NAME, 0, winreg.REG_SZ, _startup_command()
                )
            else:
                try:
                    winreg.DeleteValue(key, VALUE_NAME)
                except FileNotFoundError:
                    pass
        return True, "Автозапуск с Windows обновлён"
    except OSError as exc:
        return False, f"Не удалось обновить автозапуск: {exc}"
