# -*- coding: utf-8 -*-
"""Карточка маскота: призрак (QPixmap, KeepAspectRatio, SmoothTransformation)
и текстовый пузырь внутри карточки."""

from __future__ import annotations

from PySide6.QtCore import QRectF, Qt
from PySide6.QtGui import QColor, QPainter, QPainterPath, QPen, QPixmap
from PySide6.QtWidgets import QFrame, QLabel, QSizePolicy, QVBoxLayout, QWidget

from ZapretCuteGUI.config import assets_dir

MASCOT_SIZE = 190  # px, в диапазоне 180–200 по ТЗ

BUBBLE_RUNNING = "Все преграды сняты! Let's go!"
BUBBLE_STOPPED = "Нажми ▶, когда будешь готов"


class SpeechBubble(QFrame):
    """Скруглённый пузырь с хвостом сверху (смотрит на маскота)."""

    def __init__(self, text: str = "", parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self.setSizePolicy(QSizePolicy.Expanding, QSizePolicy.Minimum)
        self._label = QLabel(text, self)
        self._label.setWordWrap(True)
        self._label.setAlignment(Qt.AlignCenter)
        self._label.setStyleSheet("color: #3B2A33; font-size: 10.5pt; font-weight: 600; background: transparent;")
        layout = QVBoxLayout(self)
        layout.setContentsMargins(16, 22, 16, 16)  # сверху место под хвост
        layout.addWidget(self._label)

    def setText(self, text: str) -> None:  # noqa: N802
        self._label.setText(text)

    def paintEvent(self, event) -> None:  # noqa: N802
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing, True)
        body = QRectF(0, 12, self.width(), self.height() - 12)
        path = QPainterPath()
        path.addRoundedRect(body, 14, 14)

        # хвост
        cx = self.width() / 2
        tail = QPainterPath()
        tail.moveTo(cx - 11, 16)
        tail.lineTo(cx, 1)
        tail.lineTo(cx + 11, 16)
        tail.closeSubpath()

        p.fillPath(path, QColor("#FFFFFF"))
        p.fillPath(tail, QColor("#FFFFFF"))

        pen = QPen(QColor("#FFC2D9"), 1.6)
        p.setPen(pen)
        p.setBrush(Qt.NoBrush)
        p.drawPath(path)
        p.drawLine(int(cx - 11), 16, int(cx), 1)
        p.drawLine(int(cx), 1, int(cx + 11), 16)
        p.end()


class MascotCard(QFrame):
    """Правая карточка с маскотом (фиксированная ширина, призрак без растяжения)."""

    def __init__(self, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self.setObjectName("MascotCard")
        self.setFixedWidth(260)
        self.setSizePolicy(QSizePolicy.Fixed, QSizePolicy.Expanding)

        layout = QVBoxLayout(self)
        layout.setContentsMargins(18, 18, 18, 18)
        layout.setSpacing(14)
        layout.addStretch(1)

        self._ghost = QLabel()
        self._ghost.setAlignment(Qt.AlignCenter)
        self._ghost.setAttribute(Qt.WA_TranslucentBackground, True)
        self._set_ghost_pixmap()
        layout.addWidget(self._ghost)

        self._bubble = SpeechBubble(BUBBLE_STOPPED)
        layout.addWidget(self._bubble)

        layout.addStretch(1)

    def _set_ghost_pixmap(self) -> None:
        """Призрак: QPixmap + KeepAspectRatio + SmoothTransformation, без растяжения."""
        src = QPixmap(str(assets_dir() / "ghost_512.png"))
        scaled = src.scaled(
            MASCOT_SIZE,
            MASCOT_SIZE,
            Qt.KeepAspectRatio,
            Qt.SmoothTransformation,
        )
        self._ghost.setPixmap(scaled)

    def set_running(self, running: bool) -> None:
        self._bubble.setText(BUBBLE_RUNNING if running else BUBBLE_STOPPED)
