# -*- coding: utf-8 -*-
"""Поиск распакованной папки zapret (с .bat-стратегиями и lists/)."""

from __future__ import annotations

import sys
from pathlib import Path

from ZapretCuteGUI.config import package_dir, project_root


def is_zapret_dir(path: Path) -> bool:
    """Похоже ли это на распакованную папку zapret."""
    if not path.is_dir():
        return False
    return any(path.glob("*.bat")) or (path / "lists").is_dir() or (path / "bin").is_dir()


def candidate_dirs(configured: str = "") -> list[Path]:
    """Кандидаты в порядке приоритета."""
    out: list[Path] = []
    if configured:
        out.append(Path(configured).expanduser())
    out.append(package_dir() / "zapret")        # встроенная папка ZapretCuteGUI/zapret/
    out.append(project_root() / "zapret")       # рядом с main.py
    exe_dir = Path(sys.executable).resolve().parent
    out.append(exe_dir / "zapret")              # рядом с exe/интерпретатором
    out.append(Path.cwd() / "zapret")
    seen: set[Path] = set()
    uniq: list[Path] = []
    for p in out:
        try:
            rp = p.resolve()
        except OSError:
            rp = p
        if rp not in seen:
            seen.add(rp)
            uniq.append(p)
    return uniq


def find_zapret_dir(configured: str = "") -> Path | None:
    """Возвращает первую подходящую папку zapret или None."""
    for cand in candidate_dirs(configured):
        if is_zapret_dir(cand):
            return cand
    return None


def lists_dir(zapret_dir: Path) -> Path:
    return Path(zapret_dir) / "lists"
