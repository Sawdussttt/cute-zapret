# -*- coding: utf-8 -*-
"""Сканирование .bat-стратегий в папке zapret и разбор их профилей."""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

# служебные .bat, которые стратегиями не являются
SKIP_STEMS = {"service", "install", "uninstall", "start", "stop", "update", "checkupdate"}

_FAMILY_BLURB = {
    "general": "Базовая стабильная стратегия",
    "fake-tls": "Fake TLS — маскировка трафика под TLS",
    "simple-fake": "Простой fake-запрос — быстрый и лёгкий",
    "exp": "Экспериментальный профиль",
}


@dataclass(frozen=True)
class Strategy:
    """Одна .bat-стратегия из папки zapret."""

    name: str
    path: Path
    family: str = "general"
    modes: tuple = field(default_factory=tuple)

    @property
    def title(self) -> str:
        return self.name

    @property
    def family_blurb(self) -> str:
        return _FAMILY_BLURB.get(self.family, "Стратегия обхода DPI")

    @property
    def modes_text(self) -> str:
        return ", ".join(self.modes) if self.modes else "—"

    @property
    def description(self) -> str:
        return f"{self.family_blurb}. Профиль: {self.modes_text}"


def _family_of(stem: str) -> str:
    up = stem.upper()
    if "FAKE TLS" in up:
        return "fake-tls"
    if "SIMPLE FAKE" in up:
        return "simple-fake"
    if "EXP" in up:
        return "exp"
    return "general"


def _modes_of(text: str) -> tuple:
    """Уникальные режимы десинхронизации из аргументов --lua-desync/--desync."""
    found: list[str] = []
    for m in re.finditer(r"--(?:lua-)?desync=([a-z0-9]+)", text, re.IGNORECASE):
        mode = m.group(1).lower()
        if mode not in found:
            found.append(mode)
    return tuple(found[:6])


def _natural_key(name: str) -> str:
    """Сортировка с учётом чисел: general (ALT) < general (ALT2) < general (ALT10)."""
    return re.sub(r"\d+", lambda m: m.group().zfill(4), name.casefold())


def scan(zapret_dir: Path) -> list[Strategy]:
    """Все рабочие .bat-стратегии папки zapret (без служебных скриптов)."""
    zapret_dir = Path(zapret_dir)
    out: list[Strategy] = []
    for bat in zapret_dir.glob("*.bat"):
        if bat.stem.casefold() in SKIP_STEMS:
            continue
        try:
            text = bat.read_text(encoding="utf-8", errors="replace")
        except OSError:
            text = ""
        out.append(
            Strategy(
                name=bat.stem,
                path=bat,
                family=_family_of(bat.stem),
                modes=_modes_of(text),
            )
        )
    out.sort(key=lambda s: _natural_key(s.name))
    return out


def find(zapret_dir: Path, name: str) -> Strategy | None:
    for st in scan(zapret_dir):
        if st.name == name:
            return st
    return None
