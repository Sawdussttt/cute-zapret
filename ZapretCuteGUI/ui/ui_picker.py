# -*- coding: utf-8 -*-
"""Окно «Подбор стратегий»: быстрый выбор под конкретную проблему."""

from __future__ import annotations

from PySide6.QtCore import Signal
from PySide6.QtWidgets import (
    QButtonGroup,
    QHBoxLayout,
    QLabel,
    QPushButton,
    QSizePolicy,
    QVBoxLayout,
    QWidget,
)

from ZapretCuteGUI.core import strategies as S
from ZapretCuteGUI.ui import icons as I
from ZapretCuteGUI.ui.subwindow import BaseSubWindow
from ZapretCuteGUI.ui.widgets import Card

# какие стратегии пробовать в первую очередь (по опыту сообщества)
RECOMMENDATIONS: dict[str, list[str]] = {
    "youtube": [
        "general (FAKE TLS AUTO)",
        "general (FAKE TLS AUTO ALT)",
        "general (ALT)",
    ],
    "discord": [
        "general (ALT)",
        "general (SIMPLE FAKE)",
        "general",
    ],
    "sites": [
        "general",
        "general (ALT2)",
        "general (SIMPLE FAKE ALT)",
    ],
    "games": [
        "general (EXP)",
        "general (ALT5)",
        "general (ALT6)",
    ],
    "auto": [
        "general",
        "general (ALT)",
        "general (FAKE TLS AUTO)",
    ],
}

SYMPTOMS = [
    ("youtube", "YouTube тормозит\nили не грузится"),
    ("discord", "Discord: нет голоса,\nмедиа, звонков"),
    ("sites", "Сайты открываются\nчерез раз"),
    ("games", "Игры и Steam"),
    ("auto", "Не знаю —\nподобрать за меня"),
]

TILE_CSS = """
QPushButton {
    background: white; border: 1.5px solid #F0CBDA; border-radius: 14px;
    padding: 14px 10px; font-weight: 600; font-size: 10pt; color: #3B2A33;
}
QPushButton:hover { background: #FFE3EE; border-color: #F2568D; }
QPushButton:checked { background: #F2568D; border-color: #F2568D; color: white; }
"""


class PickerWindow(BaseSubWindow):
    """Подбор стратегии под симптом."""

    runRequested = Signal(str)

    def __init__(self, parent: QWidget | None = None) -> None:
        super().__init__(
            "Подбор стратегий",
            "Выберите проблему — покажем, с чего начать. Если не поможет, переберите варианты",
            parent,
        )
        self._parent = parent
        self._current = "auto"
        self._build()

    def _build(self) -> None:
        # 1. Симптомы
        card1 = Card("Шаг 1. Что не работает?", "target")
        row = QHBoxLayout()
        row.setSpacing(10)
        self.group = QButtonGroup(self)
        self.group.setExclusive(True)
        for key, text in SYMPTOMS:
            btn = QPushButton(text)
            btn.setCheckable(True)
            btn.setStyleSheet(TILE_CSS)
            btn.setSizePolicy(QSizePolicy.Expanding, QSizePolicy.Fixed)
            btn.setMinimumHeight(72)
            self.group.addButton(btn)
            btn.setProperty("symptom", key)
            btn.clicked.connect(self._on_symptom)
            row.addWidget(btn, 1)
            if key == "auto":
                btn.setChecked(True)
        card1.body.addLayout(row)
        self.content.addWidget(card1)

        # 2. Рекомендации
        card2 = Card("Шаг 2. Рекомендуем попробовать", "sparkle")
        self.reco_box = QVBoxLayout()
        self.reco_box.setSpacing(10)
        card2.body.addLayout(self.reco_box)
        self.content.addWidget(card2, 1)

        # 3. Совет
        card3 = Card("Совет", "info")
        tip = QLabel(
            "Нет универсальной стратегии: обход DPI зависит от провайдера. "
            "Начните с рекомендаций, а если эффекта нет — откройте раздел «Стратегии» "
            "и поочерёдно проверьте варианты ALT2–ALT14. После смены стратегии "
            "перезапустите защиту."
        )
        tip.setObjectName("HintText")
        tip.setWordWrap(True)
        card3.body.addWidget(tip)
        self.content.addWidget(card3)

        self._fill_recommendations()

    def _on_symptom(self) -> None:
        btn = self.group.checkedButton()
        if btn is not None:
            self._current = btn.property("symptom") or "auto"
        self._fill_recommendations()

    def _fill_recommendations(self) -> None:
        while self.reco_box.count():
            item = self.reco_box.takeAt(0)
            w = item.widget()
            if w is not None:
                w.deleteLater()

        parent = self._parent
        zapret_dir = getattr(parent, "zapret_dir", None)
        by_name = {st.name: st for st in (S.scan(zapret_dir) if zapret_dir else [])}

        names = RECOMMENDATIONS.get(self._current, RECOMMENDATIONS["auto"])
        shown = 0
        for name in names:
            st = by_name.get(name)
            if st is None:
                continue
            self.reco_box.addWidget(self._reco_row(st))
            shown += 1
        if shown == 0:
            empty = QLabel("Папка zapret не выбрана — стратегии появятся после её выбора.")
            empty.setObjectName("HintText")
            empty.setWordWrap(True)
            self.reco_box.addWidget(empty)

    def _reco_row(self, st: S.Strategy) -> QWidget:
        row = QWidget()
        lay = QHBoxLayout(row)
        lay.setContentsMargins(0, 2, 0, 2)
        lay.setSpacing(12)

        icon = QLabel()
        icon.setPixmap(I.svg_pixmap("chevron-right", "#F2568D", 18))
        lay.addWidget(icon)

        col = QVBoxLayout()
        col.setSpacing(1)
        name = QLabel(st.title)
        name.setStyleSheet("font-weight: 700; font-size: 11pt;")
        desc = QLabel(st.description)
        desc.setObjectName("HintText")
        desc.setWordWrap(True)
        col.addWidget(name)
        col.addWidget(desc)
        lay.addLayout(col, 1)

        btn = QPushButton("Применить и запустить")
        btn.setObjectName("AccentButton")
        btn.setMinimumHeight(42)
        btn.clicked.connect(lambda: self.runRequested.emit(st.name))
        lay.addWidget(btn)
        return row
