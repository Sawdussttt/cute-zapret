# -*- coding: utf-8 -*-
"""Окно «Стратегии»: список .bat-стратегий из папки zapret."""

from __future__ import annotations

import subprocess
import sys

from PySide6.QtCore import Signal
from PySide6.QtGui import QBrush, QColor, QFont
from PySide6.QtWidgets import (
    QAbstractItemView,
    QHBoxLayout,
    QLabel,
    QLineEdit,
    QMessageBox,
    QPushButton,
    QTableWidget,
    QTableWidgetItem,
    QWidget,
)

from ZapretCuteGUI.core import strategies as S
from ZapretCuteGUI.ui import icons as I
from ZapretCuteGUI.ui.subwindow import BaseSubWindow
from ZapretCuteGUI.ui.widgets import IconButton

COLUMNS = ("Стратегия", "Семейство", "Профиль десинхронизации")


class StrategiesWindow(BaseSubWindow):
    """Просмотр и выбор стратегий."""

    strategyActivated = Signal(str)  # выбрана активная стратегия
    runRequested = Signal(str)       # запустить с этой стратегией

    def __init__(self, parent: QWidget | None = None) -> None:
        super().__init__(
            "Стратегии",
            "Все .bat-стратегии из папки zapret — выберите подходящую вашему провайдеру",
            parent,
        )
        self._parent = parent
        self._all: list[S.Strategy] = []
        self._build()
        self.reload()

    # ---------- UI ----------
    def _build(self) -> None:
        # панель: поиск + обновить
        bar = QHBoxLayout()
        bar.setSpacing(10)
        self.search = QLineEdit()
        self.search.setPlaceholderText("Поиск стратегии…")
        self.search.setClearButtonEnabled(True)
        self.search.textChanged.connect(self._apply_filter)
        bar.addWidget(self.search, 1)

        self.count_label = QLabel("")
        self.count_label.setObjectName("HintText")
        bar.addWidget(self.count_label)

        refresh = IconButton("refresh", "Обновить список", "#F2568D")
        refresh.clicked.connect(self.reload)
        bar.addWidget(refresh)
        self.content.addLayout(bar)

        # таблица
        self.table = QTableWidget(0, len(COLUMNS))
        self.table.setHorizontalHeaderLabels(COLUMNS)
        self.table.setSelectionBehavior(QAbstractItemView.SelectRows)
        self.table.setSelectionMode(QAbstractItemView.SingleSelection)
        self.table.setEditTriggers(QAbstractItemView.NoEditTriggers)
        self.table.setAlternatingRowColors(True)
        self.table.verticalHeader().setVisible(False)
        self.table.setShowGrid(False)
        header = self.table.horizontalHeader()
        header.setStretchLastSection(True)
        header.setSectionResizeMode(0, header.ResizeMode.ResizeToContents)
        header.setSectionResizeMode(1, header.ResizeMode.ResizeToContents)
        self.table.itemDoubleClicked.connect(self._activate_selected)
        self.content.addWidget(self.table, 1)

        # кнопки
        actions = QHBoxLayout()
        actions.setSpacing(12)

        self.btn_activate = QPushButton("Сделать активной")
        self.btn_activate.setObjectName("AccentButton")
        self.btn_activate.setIcon(I.svg_icon("check", "#FFFFFF", 20))
        self.btn_activate.setMinimumHeight(46)
        self.btn_activate.clicked.connect(self._activate_selected)

        self.btn_run = QPushButton("Запустить с этой стратегией")
        self.btn_run.setObjectName("SecondaryButton")
        self.btn_run.setIcon(I.svg_icon("play", "#B03A6B", 20))
        self.btn_run.setMinimumHeight(46)
        self.btn_run.clicked.connect(self._run_selected)

        self.btn_folder = QPushButton("Открыть папку zapret")
        self.btn_folder.setObjectName("SecondaryButton")
        self.btn_folder.setIcon(I.svg_icon("folder", "#B03A6B", 20))
        self.btn_folder.setMinimumHeight(46)
        self.btn_folder.clicked.connect(self._open_folder)

        actions.addWidget(self.btn_activate, 1)
        actions.addWidget(self.btn_run, 2)
        actions.addWidget(self.btn_folder, 1)
        self.content.addLayout(actions)

    # ---------- данные ----------
    def reload(self) -> None:
        parent = self._parent
        zapret_dir = getattr(parent, "zapret_dir", None)
        self._all = S.scan(zapret_dir) if zapret_dir else []
        self._apply_filter(self.search.text())

    def _apply_filter(self, text: str) -> None:
        needle = text.strip().casefold()
        rows = [
            st for st in self._all
            if not needle or needle in st.name.casefold() or needle in st.modes_text.casefold()
        ]
        self._fill(rows)

    def _fill(self, rows: list[S.Strategy]) -> None:
        active_name = ""
        parent = self._parent
        if parent is not None and hasattr(parent, "settings"):
            active_name = parent.settings.active_strategy

        self.table.setRowCount(len(rows))
        active_font = QFont(self.font())
        active_font.setBold(True)
        active_bg = QBrush(QColor("#FFE3EE"))

        for r, st in enumerate(rows):
            items = [
                QTableWidgetItem(st.title),
                QTableWidgetItem(st.family_blurb),
                QTableWidgetItem(st.modes_text),
            ]
            for c, item in enumerate(items):
                item.setToolTip(f"{st.name}.bat\n{st.description}")
                self.table.setItem(r, c, item)
            if st.name == active_name:
                for c in range(len(COLUMNS)):
                    it = self.table.item(r, c)
                    it.setBackground(active_bg)
                    it.setFont(active_font)
                self.table.item(r, 0).setText(f"{st.title}  ·  активная")
        self.table.resizeRowsToContents()
        self.count_label.setText(f"стратегий: {len(rows)}")

    def _selected(self) -> S.Strategy | None:
        row = self.table.currentRow()
        if row < 0:
            return None
        name_item = self.table.item(row, 0)
        if name_item is None:
            return None
        name = name_item.text().replace("  ·  активная", "")
        for st in self._all:
            if st.name == name:
                return st
        return None

    # ---------- действия ----------
    def _activate_selected(self, *args) -> None:
        st = self._selected()
        if st is None:
            QMessageBox.information(self, "Стратегии", "Сначала выберите стратегию в списке.")
            return
        self.strategyActivated.emit(st.name)
        self.reload()

    def _run_selected(self) -> None:
        st = self._selected()
        if st is None:
            QMessageBox.information(self, "Стратегии", "Сначала выберите стратегию в списке.")
            return
        self.runRequested.emit(st.name)

    def _open_folder(self) -> None:
        parent = self._parent
        zapret_dir = getattr(parent, "zapret_dir", None)
        if not zapret_dir:
            QMessageBox.information(self, "Стратегии", "Папка zapret не выбрана.")
            return
        if sys.platform.startswith("win"):
            subprocess.Popen(["explorer", str(zapret_dir)])
        else:
            subprocess.Popen(["xdg-open", str(zapret_dir)])
