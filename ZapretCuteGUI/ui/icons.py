# -*- coding: utf-8 -*-
"""Загрузка SVG-иконок из assets/icons и рендер в QPixmap/QIcon.

Вместо эмодзи (квадратики □ на Windows) — векторные SVG, которые
одинаково рендерятся везде через QtSvg.
"""

from __future__ import annotations

from PySide6.QtCore import QByteArray, QRectF, Qt
from PySide6.QtGui import QIcon, QPainter, QPixmap
from PySide6.QtSvg import QSvgRenderer

from ZapretCuteGUI.config import icons_dir

_cache: dict[tuple, QPixmap] = {}


def svg_pixmap(name: str, color: str = "#3B2A33", size: int = 24) -> QPixmap:
    """Pixmap иконки `name` цвета `color`, логического размера size (x2 для чёткости)."""
    key = (name, color.lower(), size)
    cached = _cache.get(key)
    if cached is not None:
        return cached

    path = icons_dir() / f"{name}.svg"
    svg = path.read_text(encoding="utf-8").replace("currentColor", color)
    renderer = QSvgRenderer(QByteArray(svg.encode("utf-8")))

    scale = 2  # суперсэмплинг — ровные края на любом DPI
    pm = QPixmap(size * scale, size * scale)
    pm.fill(Qt.transparent)
    painter = QPainter(pm)
    painter.setRenderHint(QPainter.Antialiasing, True)
    renderer.render(painter, QRectF(0, 0, size * scale, size * scale))
    painter.end()
    pm.setDevicePixelRatio(scale)

    _cache[key] = pm
    return pm


def svg_icon(name: str, color: str = "#3B2A33", size: int = 24) -> QIcon:
    return QIcon(svg_pixmap(name, color, size))
