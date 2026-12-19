# -*- coding: utf-8 -*-
"""Smoke-тест ядра ZapretCuteGUI (без Qt): стратегии, списки, конфиг, пути.

Запуск:  .venv/bin/python tools/smoke_test.py
"""

from __future__ import annotations

import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from ZapretCuteGUI.config import Settings, settings_file  # noqa: E402
from ZapretCuteGUI.core import domain_lists as DL  # noqa: E402
from ZapretCuteGUI.core import paths, strategies  # noqa: E402

FAILED = 0


def check(cond: bool, msg: str) -> None:
    global FAILED
    if cond:
        print(f"  ok: {msg}")
    else:
        FAILED += 1
        print(f"  FAIL: {msg}")


def main() -> int:
    print("1. Поиск папки zapret")
    zdir = paths.find_zapret_dir("")
    check(zdir is not None, f"папка zapret найдена: {zdir}")
    check(paths.is_zapret_dir(zdir), "папка валидна (.bat / lists / bin)")

    print("2. Стратегии")
    sts = strategies.scan(zdir)
    check(len(sts) == 24, f"стратегий найдено: {len(sts)} (ожидалось 24)")
    names = [s.name for s in sts]
    check(names[0] == "general", "первая — general")
    check("general (ALT)" in names, "general (ALT) присутствует")
    check(names.index("general (ALT)") < names.index("general (ALT2)"), "сортировка: ALT < ALT2")
    check("service" not in names, "service.bat не считается стратегией")
    alt = strategies.find(zdir, "general (ALT)")
    check(alt is not None and alt.modes, f"профиль разобран: {alt.modes if alt else None}")

    print("3. Списки доменов (просмотр/добавление/удаление/save с .bak, UTF-8)")
    ldir = paths.lists_dir(zdir)
    lists = DL.scan_lists(ldir)
    check(len(lists) >= 4, f"файлов списков: {len(lists)}")
    names_l = [d.name for d in lists]
    check("list-general.txt" in names_l and "list-google.txt" in names_l, f"списки: {names_l}")

    # операции во временной папке, чтобы не трогать боевые файлы
    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp) / "list-test.txt"
        tmp_path.write_text("youtube.com\n^dns.google\n", encoding="utf-8")
        dl = DL.load(tmp_path)
        check(dl.entry_count == 2, "просмотр: 2 записи")
        check(dl.add_entry("googlevideo.com"), "добавление записи")
        check(not dl.add_entry("youtube.com"), "дубликат отклонён")
        check(not dl.add_entry("плохой домен!"), "невалидная запись отклонена")
        dl.remove_entries(["^dns.google"])
        check(dl.entry_count == 2, "после удаления осталось 2 записи")
        saved = dl.save()
        check(saved is not None, "файл сохранён")
        bak = tmp_path.with_name(tmp_path.name + ".bak")
        check(bak.exists(), "резервная копия .bak создана")
        check(
            bak.read_text(encoding="utf-8") == "youtube.com\n^dns.google\n",
            ".bak содержит исходное содержимое",
        )
        text = tmp_path.read_text(encoding="utf-8")
        check("googlevideo.com" in text and "youtube.com" in text, "содержимое после записи корректно")
        check("\r" not in text, "переводы строк Unix-стиля, UTF-8 без BOM")
        dl2 = DL.load(tmp_path)
        check(dl2.entry_count == 2, "повторное чтение после сохранения")
        check(DL.plural_records(1) == "1 запись" and DL.plural_records(5) == "5 записей",
              "плюрализация записей")

    print("4. Конфигурация")
    check(settings_file().name == "config.json", "файл настроек — config.json")
    s = Settings()
    check(isinstance(s.autostart_windows, bool), "флаги-булевы")

    print("5. UTF-8 в списках проекта")
    real = ldir / "list-google.txt"
    if real.exists():
        data = real.read_bytes()
        try:
            data.decode("utf-8")
            check(True, "list-google.txt — валидный UTF-8")
        except UnicodeDecodeError:
            check(False, "list-google.txt — НЕ UTF-8")

    print()
    if FAILED:
        print(f"ПРОВАЛЕНО проверок: {FAILED}")
        return 1
    print("Все проверки пройдены.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
