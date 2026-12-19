# -*- coding: utf-8 -*-
"""Общие виджеты: карточки, тумблер, бейдж, плита навигации и т.п."""

from __future__ import annotations

from PySide6.QtCore import (
    Property,
    QPropertyAnimation,
    QRectF,
    QSize,
    Qt,
    Signal,
)
from PySide6.QtGui import QColor, QFont, QPainter
from PySide6.QtWidgets import (
    QFrame,
    QHBoxLayout,
    QLabel,
    QSizePolicy,
    QToolButton,
    QVBoxLayout,
    QWidget,
)

from ZapretCuteGUI.ui import icons as I


class Card(QFrame):
    """Белая карточка с заголовком и содержимым."""

    def __init__(self, title: str = "", icon: str = "", parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self.setObjectName("Card")
        self._layout = QVBoxLayout(self)
        self._layout.setContentsMargins(16, 12, 16, 14)
        self._layout.setSpacing(10)

        if title:
            head = QWidget()
            head_l = QHBoxLayout(head)
            head_l.setContentsMargins(0, 0, 0, 0)
            head_l.setSpacing(8)
            if icon:
                lbl = QLabel()
                lbl.setPixmap(I.svg_pixmap(icon, "#F2568D", 20))
                head_l.addWidget(lbl)
            t = QLabel(title)
            t.setObjectName("CardTitle")
            head_l.addWidget(t)
            head_l.addStretch(1)
            self._layout.addWidget(head)

    @property
    def body(self) -> QVBoxLayout:
        return self._layout


class ToggleSwitch(QWidget):
    """Тумблер с плавной анимацией."""

    toggled = Signal(bool)

    def __init__(self, checked: bool = False, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self._checked = checked
        self._progress = 1.0 if checked else 0.0
        self.setCursor(Qt.PointingHandCursor)
        self.setFixedSize(48, 28)

        self._anim = QPropertyAnimation(self, b"progress", self)
        self._anim.setDuration(160)

    # — свойство для анимации —
    def _get_progress(self) -> float:
        return self._progress

    def _set_progress(self, value: float) -> None:
        self._progress = value
        self.update()

    progress = Property(float, _get_progress, _set_progress)

    @property
    def checked(self) -> bool:
        return self._checked

    def setChecked(self, checked: bool, *, emit: bool = False) -> None:
        checked = bool(checked)
        if checked == self._checked:
            return
        self._checked = checked
        self._anim.stop()
        self._anim.setStartValue(self._progress)
        self._anim.setEndValue(1.0 if checked else 0.0)
        self._anim.start()
        if emit:
            self.toggled.emit(checked)

    def mousePressEvent(self, event) -> None:  # noqa: N802
        self.setChecked(not self._checked, emit=True)
        event.accept()

    def sizeHint(self) -> QSize:  # noqa: N802
        return QSize(48, 28)

    def paintEvent(self, event) -> None:  # noqa: N802
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing, True)
        rect = QRectF(0, 2, 48, 24)
        on = QColor("#F2568D")
        off = QColor("#DCC6D0")
        color = QColor(off)
        if self._progress > 0:
            color = QColor(
                int(off.red() + (on.red() - off.red()) * self._progress),
                int(off.green() + (on.green() - off.green()) * self._progress),
                int(off.blue() + (on.blue() - off.blue()) * self._progress),
            )
        p.setBrush(color)
        p.setPen(Qt.NoPen)
        p.drawRoundedRect(rect, 12, 12)

        knob_x = 4 + (48 - 8 - 20) * self._progress
        p.setBrush(QColor("#FFFFFF"))
        p.drawEllipse(QRectF(knob_x, 6, 20, 20))
        p.end()


class ToggleRow(QWidget):
    """Строка с тумблером: заголовок + описание."""

    def __init__(
        self,
        title: str,
        description: str,
        checked: bool = False,
        parent: QWidget | None = None,
    ) -> None:
        super().__init__(parent)
        layout = QHBoxLayout(self)
        layout.setContentsMargins(0, 4, 0, 4)
        layout.setSpacing(14)

        self.switch = ToggleSwitch(checked)
        layout.addWidget(self.switch, 0, Qt.AlignTop)

        text_col = QVBoxLayout()
        text_col.setSpacing(2)
        t = QLabel(title)
        t.setObjectName("CardTitle")
        d = QLabel(description)
        d.setObjectName("HintText")
        d.setWordWrap(True)
        text_col.addWidget(t)
        text_col.addWidget(d)
        layout.addLayout(text_col, 1)

        self.switch.toggled.connect(self._on_toggled)
        self._external = None

    def _on_toggled(self, value: bool) -> None:
        if self._external is not None:
            self._external(value)

    def on_change(self, callback) -> None:
        self._external = callback

    def isChecked(self) -> bool:
        return self.switch.checked

    def setChecked(self, checked: bool) -> None:
        self.switch.setChecked(checked)


class Dot(QWidget):
    """Круглый индикатор."""

    def __init__(self, color: str, diameter: int = 10, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self._color = QColor(color)
        self.setFixedSize(diameter, diameter)

    def paintEvent(self, event) -> None:  # noqa: N802
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing, True)
        p.setPen(Qt.NoPen)
        p.setBrush(self._color)
        p.drawEllipse(0, 0, self.width(), self.height())
        p.end()


class StatusBadge(QFrame):
    """Компактный бейдж статуса: точка + текст."""

    def __init__(self, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self._layout = QHBoxLayout(self)
        self._layout.setContentsMargins(12, 5, 12, 5)
        self._layout.setSpacing(7)
        self._dot = Dot("#178A54", 9)
        self._label = QLabel("Остановлен")
        self._layout.addWidget(self._dot)
        self._layout.addWidget(self._label)

    def setRunning(self, running: bool) -> None:  # noqa: N802
        if running:
            self.setObjectName("BadgeRunning")
            self._label.setObjectName("BadgeTextRunning")
            self._dot._color = QColor("#178A54")
            self._label.setText("Работает")
        else:
            self.setObjectName("BadgeStopped")
            self._label.setObjectName("BadgeTextStopped")
            self._dot._color = QColor("#B39AA5")
            self._label.setText("Остановлен")
        self.style().unpolish(self)
        self.style().polish(self)
        self._dot.update()


class ElidedLabel(QWidget):
    """Текст с обрезкой посередине и подсказкой полного значения."""

    def __init__(self, text: str = "", parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self._text = text
        self.setToolTip(text)
        self.setSizePolicy(QSizePolicy.Expanding, QSizePolicy.Fixed)
        self.setMinimumHeight(22)

    def setText(self, text: str) -> None:  # noqa: N802
        self._text = text
        self.setToolTip(text)
        self.update()

    def text(self) -> str:
        return self._text

    def paintEvent(self, event) -> None:  # noqa: N802
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing, True)
        font = QFont(self.font())
        p.setFont(font)
        p.setPen(QColor("#8A6E7B"))
        metrics = p.fontMetrics()
        elided = metrics.elidedText(self._text, Qt.ElideMiddle, self.width())
        p.drawText(self.rect(), Qt.AlignVCenter | Qt.AlignLeft, elided)
        p.end()


class PathPill(QFrame):
    """Путь к папке zapret: иконка + обрезанный текст + подсказка + копировать."""

    def __init__(self, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self.setObjectName("Chip")
        layout = QHBoxLayout(self)
        layout.setContentsMargins(12, 6, 8, 6)
        layout.setSpacing(8)

        folder = QLabel()
        folder.setPixmap(I.svg_pixmap("folder", "#F2568D", 18))
        layout.addWidget(folder)

        self._elided = ElidedLabel()
        layout.addWidget(self._elided, 1)

        self._copy_btn = QToolButton()
        self._copy_btn.setObjectName("IconButton")
        self._copy_btn.setIcon(I.svg_icon("copy", "#8A6E7B", 18))
        self._copy_btn.setToolTip("Скопировать путь")
        self._copy_btn.clicked.connect(self._copy)
        layout.addWidget(self._copy_btn)
        self._path = ""

    def setPath(self, path: str) -> None:  # noqa: N802
        self._path = path
        self._elided.setText(path)

    def _copy(self) -> None:
        from PySide6.QtWidgets import QApplication  # noqa: PLC0415

        QApplication.clipboard().setText(self._path)


class NavTile(QFrame):
    """Кнопка-плитка для раздела навигации: иконка + текст с переносом."""

    clicked = Signal()

    def __init__(self, text: str, icon: str, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self.setObjectName("NavTile")
        self.setCursor(Qt.PointingHandCursor)
        self.setSizePolicy(QSizePolicy.Expanding, QSizePolicy.Fixed)
        self.setMinimumHeight(72)

        lay = QVBoxLayout(self)
        lay.setContentsMargins(8, 12, 8, 10)
        lay.setSpacing(6)

        icon_lbl = QLabel()
        icon_lbl.setAlignment(Qt.AlignCenter)
        icon_lbl.setPixmap(I.svg_pixmap(icon, "#F2568D", 24))
        icon_lbl.setStyleSheet("background: transparent;")
        lay.addWidget(icon_lbl)

        text_lbl = QLabel(text)
        text_lbl.setAlignment(Qt.AlignCenter)
        text_lbl.setWordWrap(True)
        text_lbl.setStyleSheet(
            "color: #3B2A33; font-weight: 600; font-size: 9.5pt; background: transparent;"
        )
        lay.addWidget(text_lbl)

    def mousePressEvent(self, event) -> None:  # noqa: N802
        event.accept()

    def mouseReleaseEvent(self, event) -> None:  # noqa: N802
        if event.button() == Qt.LeftButton and self.rect().contains(event.pos()):
            self.clicked.emit()
        event.accept()


class IconButton(QToolButton):
    """Квадратная кнопка-иконка."""

    def __init__(self, icon: str, tooltip: str = "", color: str = "#8A6E7B", parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self.setObjectName("IconButton")
        self.setIcon(I.svg_icon(icon, color, 20))
        self.setIconSize(QSize(20, 20))
        if tooltip:
            self.setToolTip(tooltip)
        self.setFixedSize(34, 34)
