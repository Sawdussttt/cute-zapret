# -*- coding: utf-8 -*-
"""Окно «Списки доменов»: просмотр, добавление, удаление, сохранение с .bak.

Вся работа с файлами — в UTF-8 (без BOM); перед перезаписью создаётся
резервная копия <файл>.bak.
"""

from __future__ import annotations

from PySide6.QtGui import QColor
from PySide6.QtWidgets import (
    QAbstractItemView,
    QHBoxLayout,
    QInputDialog,
    QLabel,
    QListWidget,
    QListWidgetItem,
    QMessageBox,
    QPushButton,
    QTableWidget,
    QTableWidgetItem,
    QVBoxLayout,
    QWidget,
)

from ZapretCuteGUI.core import domain_lists as DL
from ZapretCuteGUI.core import paths
from ZapretCuteGUI.ui import icons as I
from ZapretCuteGUI.ui.subwindow import BaseSubWindow


class ListsWindow(BaseSubWindow):
    """Списки доменов из папки zapret/lists."""

    def __init__(self, parent: QWidget | None = None) -> None:
        super().__init__(
            "Списки доменов",
            "Файлы из папки lists/: просмотр, добавление, удаление и сохранение с .bak",
            parent,
        )
        self._parent = parent
        self._lists: list[DL.DomainList] = []
        self._current: DL.DomainList | None = None
        self._build()
        self.reload()

    # ---------- UI ----------
    def _build(self) -> None:
        row = QHBoxLayout()
        row.setSpacing(14)

        # — левая колонка: файлы —
        left = QVBoxLayout()
        left.setSpacing(8)
        files_label = QLabel("Файлы списков")
        files_label.setObjectName("CardTitle")
        left.addWidget(files_label)

        self.files = QListWidget()
        self.files.setFixedWidth(280)
        self.files.currentRowChanged.connect(self._on_file_selected)
        left.addWidget(self.files, 1)

        file_hint = QLabel("Резервные копии .bak не отображаются")
        file_hint.setObjectName("HintText")
        left.addWidget(file_hint)

        row.addLayout(left)

        # — правая колонка: записи —
        right = QVBoxLayout()
        right.setSpacing(8)

        self.info = QLabel("Выберите файл слева")
        self.info.setObjectName("SubText")
        right.addWidget(self.info)

        self.table = QTableWidget(0, 1)
        self.table.setHorizontalHeaderLabels(["Запись"])
        self.table.horizontalHeader().setStretchLastSection(True)
        self.table.horizontalHeader().setSectionResizeMode(
            0, self.table.horizontalHeader().ResizeMode.Stretch
        )
        self.table.verticalHeader().setVisible(False)
        self.table.setSelectionBehavior(QAbstractItemView.SelectRows)
        self.table.setSelectionMode(QAbstractItemView.ExtendedSelection)
        self.table.setEditTriggers(QAbstractItemView.NoEditTriggers)
        self.table.setAlternatingRowColors(True)
        right.addWidget(self.table, 1)

        buttons = QHBoxLayout()
        buttons.setSpacing(12)

        self.btn_add = QPushButton("Добавить")
        self.btn_add.setObjectName("AccentButton")
        self.btn_add.setIcon(I.svg_icon("plus", "#FFFFFF", 20))
        self.btn_add.setMinimumHeight(46)
        self.btn_add.clicked.connect(self._add_entry)

        self.btn_remove = QPushButton("Удалить")
        self.btn_remove.setObjectName("SecondaryButton")
        self.btn_remove.setIcon(I.svg_icon("trash", "#B03A6B", 20))
        self.btn_remove.setMinimumHeight(46)
        self.btn_remove.clicked.connect(self._remove_entries)

        self.btn_save = QPushButton("Сохранить")
        self.btn_save.setObjectName("SecondaryButton")
        self.btn_save.setIcon(I.svg_icon("save", "#B03A6B", 20))
        self.btn_save.setMinimumHeight(46)
        self.btn_save.clicked.connect(self._save)

        buttons.addWidget(self.btn_add, 1)
        buttons.addWidget(self.btn_remove, 1)
        buttons.addWidget(self.btn_save, 1)
        buttons.addStretch(2)
        right.addLayout(buttons)

        self.status = QLabel("Перед сохранением файла создаётся резервная копия .bak · кодировка UTF-8")
        self.status.setObjectName("HintText")
        right.addWidget(self.status)

        row.addLayout(right, 1)
        self.content.addLayout(row, 1)

    # ---------- данные ----------
    def reload(self) -> None:
        parent = self._parent
        zapret_dir = getattr(parent, "zapret_dir", None)
        ldir = paths.lists_dir(zapret_dir) if zapret_dir else None
        self._lists = DL.scan_lists(ldir) if ldir else []
        self.files.clear()
        for dl in self._lists:
            item = QListWidgetItem(f"{dl.name}  ·  {DL.plural_records(dl.entry_count)}")
            self.files.addItem(item)
        if self._lists:
            self.files.setCurrentRow(0)
        else:
            self._current = None
            self.table.setRowCount(0)
            self.info.setText("Списки не найдены — проверьте папку zapret")

    def _on_file_selected(self, row: int) -> None:
        if row < 0 or row >= len(self._lists):
            return
        self._current = self._lists[row]
        self._fill_table()
        self.info.setText(f"{self._current.path}   ·   UTF-8")
        self.info.setToolTip(str(self._current.path))

    def _fill_table(self) -> None:
        dl = self._current
        if dl is None:
            self.table.setRowCount(0)
            return
        self.table.setRowCount(len(dl.lines))
        for r, line in enumerate(dl.lines):
            item = QTableWidgetItem(line)
            if line.strip().startswith("#"):
                item.setForeground(QColor("#8A6E7B"))
            self.table.setItem(r, 0, item)

    # ---------- действия ----------
    def _add_entry(self) -> None:
        dl = self._current
        if dl is None:
            QMessageBox.information(self, "Списки", "Сначала выберите файл списка.")
            return
        text, ok = QInputDialog.getText(
            self, "Добавить запись", "Домен (например youtube.com):"
        )
        if not ok or not text.strip():
            return
        entry = text.strip()
        if not DL.validate_entry(entry):
            QMessageBox.warning(
                self,
                "Некорректная запись",
                "Используйте домен без пробелов и спецсимволов.\nПример: googlevideo.com или ^dns.google",
            )
            return
        if not dl.add_entry(entry):
            QMessageBox.information(self, "Добавление", "Такая запись уже есть в списке.")
            return
        self._fill_table()
        self._update_file_label()
        self.status.setText(f"Добавлено: {entry} · не забудьте «Сохранить»")

    def _remove_entries(self) -> None:
        dl = self._current
        if dl is None:
            return
        rows = sorted({idx.row() for idx in self.table.selectedIndexes()}, reverse=True)
        if not rows:
            QMessageBox.information(self, "Удаление", "Выделите строки, которые нужно удалить.")
            return
        entries = [self.table.item(r, 0).text() for r in rows if self.table.item(r, 0)]
        dl.remove_entries(entries)
        self._fill_table()
        self._update_file_label()
        self.status.setText(f"Удалено записей: {len(entries)} · не забудьте «Сохранить»")

    def _save(self) -> None:
        dl = self._current
        if dl is None:
            QMessageBox.information(self, "Списки", "Сначала выберите файл списка.")
            return
        result = dl.save()
        if result is None:
            self.status.setStyleSheet("color: #C0392B; font-size: 9.5pt;")
            self.status.setText("Не удалось сохранить файл — проверьте права доступа")
            return
        self.status.setStyleSheet("color: #178A54; font-size: 9.5pt;")
        self.status.setText(f"Сохранено: {dl.name} · резервная копия {dl.name}.bak создана")
        self._update_file_label()

    def _update_file_label(self) -> None:
        dl = self._current
        if dl is None:
            return
        row = self.files.currentRow()
        if 0 <= row < self.files.count():
            self.files.item(row).setText(
                f"{dl.name}  ·  {DL.plural_records(dl.entry_count)}"
            )
