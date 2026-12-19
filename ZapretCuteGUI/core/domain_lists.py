# -*- coding: utf-8 -*-
"""Списки доменов: просмотр, добавление, удаление, сохранение с .bak.

Файлы читаются и пишутся в UTF-8 (без BOM). Перед перезаписью создаётся
резервная копия <имя>.bak.
"""

from __future__ import annotations

import re
import shutil
from dataclasses import dataclass, field
from pathlib import Path

ENTRY_RE = re.compile(r"^\^?[A-Za-z0-9А-Яа-яЁё.*_-]+$")

BACKUP_SUFFIX = ".bak"


def plural_records(n: int) -> str:
    """«1 запись», «2 записи», «5 записей»."""
    n10, n100 = n % 10, n % 100
    if n10 == 1 and n100 != 11:
        return f"{n} запись"
    if 2 <= n10 <= 4 and not 12 <= n100 <= 14:
        return f"{n} записи"
    return f"{n} записей"


@dataclass
class DomainList:
    """Один файл списка (например list-general.txt)."""

    name: str
    path: Path
    lines: list[str] = field(default_factory=list)

    @property
    def entries(self) -> list[str]:
        return [ln for ln in self.lines if ln.strip()]

    @property
    def entry_count(self) -> int:
        return len(self.entries)

    def add_entry(self, entry: str) -> bool:
        entry = entry.strip()
        if not entry or not ENTRY_RE.match(entry):
            return False
        if any(ln.strip().casefold() == entry.casefold() for ln in self.lines):
            return False
        self.lines.append(entry)
        return True

    def remove_entries(self, entries: list[str]) -> None:
        to_remove = {e.strip().casefold() for e in entries}
        self.lines = [
            ln for ln in self.lines if ln.strip().casefold() not in to_remove
        ]

    def save(self) -> Path | None:
        """Сохранить файл (UTF-8), предварительно создав копию .bak."""
        try:
            if self.path.exists():
                backup = self.path.with_name(self.path.name + BACKUP_SUFFIX)
                shutil.copy2(self.path, backup)
            self.path.write_text(
                "\n".join(self.lines) + ("\n" if self.lines else ""),
                encoding="utf-8",
                newline="\n",
            )
            return self.path
        except OSError:
            return None


def load(path: Path) -> DomainList:
    """Читает файл списка. UTF-8 (допускается BOM); старые cp1251 — конвертирует."""
    raw = path.read_bytes()
    text = None
    for enc in ("utf-8-sig", "cp1251"):
        try:
            text = raw.decode(enc)
            break
        except UnicodeDecodeError:
            continue
    if text is None:
        text = raw.decode("utf-8", errors="replace")
    lines = text.splitlines()
    return DomainList(name=path.name, path=path, lines=lines)


def scan_lists(lists_dir: Path) -> list[DomainList]:
    """Все списки доменов в папке lists/ (кроме резервных копий)."""
    lists_dir = Path(lists_dir)
    out: list[DomainList] = []
    if lists_dir.is_dir():
        for path in sorted(lists_dir.glob("*.txt"), key=lambda p: p.name.casefold()):
            if path.name.endswith(BACKUP_SUFFIX) or path.name.endswith(".backup"):
                continue
            try:
                out.append(load(path))
            except OSError:
                continue
    return out


def validate_entry(entry: str) -> bool:
    return bool(ENTRY_RE.match(entry.strip()))
