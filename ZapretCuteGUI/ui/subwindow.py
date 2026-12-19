# -*- coding: utf-8 -*-
"""Базовое окно раздела: заголовок с кнопкой «На главную» и закрытием."""

from __future__ import annotations

from PySide6.QtCore import Qt
from PySide6.QtWidgets import QHBoxLayout, QLabel, QVBoxLayout, QWidget

from ZapretCuteGUI.ui.widgets import IconButton


class BaseSubWindow(QWidget):
    """Окно раздела (Стратегии / Подбор / Списки) в общем стиле."""

    def __init__(self, title: str, subtitle: str = "", parent: QWidget | None = None) -> None:
        super().__init__(parent, Qt.Window)
        self.setObjectName("AppRoot")
        self.setMinimumSize(920, 600)
        self.resize(980, 640)

        root = QVBoxLayout(self)
        root.setContentsMargins(18, 16, 18, 18)
        root.setSpacing(14)

        # — шапка —
        header = QWidget()
        header.setObjectName("Card")
        header.setStyleSheet("QWidget#Card { border-radius: 16px; }")
        h = QHBoxLayout(header)
        h.setContentsMargins(14, 10, 14, 10)
        h.setSpacing(10)

        home = IconButton("home", "На главную", "#F2568D")
        home.clicked.connect(self._go_home)
        h.addWidget(home)

        col = QVBoxLayout()
        col.setSpacing(0)
        t = QLabel(title)
        t.setObjectName("AppTitle")
        t.setStyleSheet("font-size: 15pt;")
        col.addWidget(t)
        if subtitle:
            s = QLabel(subtitle)
            s.setObjectName("HintText")
            col.addWidget(s)
        h.addLayout(col, 1)

        close = IconButton("x", "Закрыть", "#8A6E7B")
        close.clicked.connect(self.close)
        h.addWidget(close)

        root.addWidget(header)

        # — содержимое —
        self.content = QVBoxLayout()
        self.content.setSpacing(14)
        root.addLayout(self.content, 1)

    def _go_home(self) -> None:
        main = self.parent()
        self.close()
        if main is not None and hasattr(main, "raise_main"):
            main.raise_main()
