# -*- coding: utf-8 -*-
"""Тема интерфейса: палитра, шрифт (Segoe UI), QSS-стили."""

from __future__ import annotations

from PySide6.QtGui import QFont
from PySide6.QtWidgets import QApplication

# — палитра —
BG = "#FDEFF5"            # фон окна — нежно-розовый
CARD = "#FFFFFF"          # белые карточки
CARD_BORDER = "#F6D9E5"
ACCENT = "#F2568D"        # акцентный розовый
ACCENT_HOVER = "#E4457C"
ACCENT_PRESS = "#D63B72"
ACCENT_SOFT = "#FFE3EE"   # мягкая заливка
TEXT = "#3B2A33"          # основной текст
TEXT2 = "#8A6E7B"         # вторичный текст
OK_BG = "#DCF7E8"
OK_TEXT = "#178A54"
STOP_BG = "#F2EEF1"
STOP_TEXT = "#8A6E7B"
MASCOT_BG = "#FFD9E8"     # розовый фон карточки маскота
MASCOT_BORDER = "#FFC2D9"
BUBBLE_BG = "#FFFFFF"
BUBBLE_BORDER = "#FFC2D9"
BORDER = "#F0CBDA"

FONT_FAMILY = "Segoe UI"


def app_font() -> QFont:
    font = QFont(FONT_FAMILY, 10)
    font.setStyleStrategy(QFont.PreferAntialias)
    return font


def apply_theme(app: QApplication) -> None:
    app.setFont(app_font())
    app.setStyleSheet(build_stylesheet())


def build_stylesheet() -> str:
    return f"""
    /* ===== База ===== */
    QWidget {{
        font-family: '{FONT_FAMILY}', 'Segoe UI Emoji', sans-serif;
        color: {TEXT};
        font-size: 10pt;
    }}
    QMainWindow, QWidget#AppRoot {{
        background: {BG};
    }}

    /* ===== Карточки ===== */
    QFrame#Card, QWidget#Card {{
        background: {CARD};
        border: 1px solid {CARD_BORDER};
        border-radius: 16px;
    }}
    QFrame#MascotCard {{
        background: {MASCOT_BG};
        border: 1px solid {MASCOT_BORDER};
        border-radius: 16px;
    }}
    QFrame#Bubble {{
        background: {BUBBLE_BG};
        border: 1px solid {BUBBLE_BORDER};
        border-radius: 14px;
    }}

    /* ===== Заголовки ===== */
    QLabel#AppTitle {{
        font-size: 17pt;
        font-weight: 700;
        color: {TEXT};
        background: transparent;
    }}
    QLabel#CardTitle {{
        font-size: 11pt;
        font-weight: 700;
        color: {TEXT};
        background: transparent;
    }}
    QLabel#BigStatus {{
        font-size: 19pt;
        font-weight: 700;
        background: transparent;
    }}
    QLabel#SubText {{
        color: {TEXT2};
        background: transparent;
    }}
    QLabel#HintText {{
        color: {TEXT2};
        background: transparent;
        font-size: 9.5pt;
    }}

    /* ===== Кнопки ===== */
    QPushButton, QToolButton {{
        border: none;
        border-radius: 12px;
        padding: 10px 18px;
        font-weight: 600;
    }}
    QPushButton#AccentButton {{
        background: {ACCENT};
        color: white;
        font-size: 11pt;
    }}
    QPushButton#AccentButton:hover {{
        background: {ACCENT_HOVER};
    }}
    QPushButton#AccentButton:pressed {{
        background: {ACCENT_PRESS};
    }}
    QPushButton#AccentButton:disabled {{
        background: {ACCENT_SOFT};
        color: #C994AA;
    }}
    QPushButton#SecondaryButton {{
        background: white;
        color: #B03A6B;
        border: 1.5px solid {BORDER};
    }}
    QPushButton#SecondaryButton:hover {{
        background: {ACCENT_SOFT};
        border-color: {ACCENT};
    }}
    QPushButton#SecondaryButton:pressed {{
        background: #FFD3E3;
    }}
    QPushButton#SecondaryButton:disabled {{
        background: #FAF6F8;
        border-color: #EBDDE4;
        color: #C9A8B6;
    }}
    QPushButton#GhostButton {{
        background: transparent;
        color: {TEXT2};
        padding: 6px 10px;
        font-weight: 600;
    }}
    QPushButton#GhostButton:hover {{
        background: {ACCENT_SOFT};
        color: #B03A6B;
    }}
    QFrame#NavTile {{
        background: white;
        border: 1.5px solid {BORDER};
        border-radius: 14px;
    }}
    QFrame#NavTile:hover {{
        background: {ACCENT_SOFT};
        border-color: {ACCENT};
    }}
    QToolButton#IconButton {{
        background: transparent;
        border: none;
        padding: 6px;
        border-radius: 8px;
    }}
    QToolButton#IconButton:hover {{
        background: {ACCENT_SOFT};
    }}

    /* ===== Бейдж статуса ===== */
    QFrame#BadgeRunning {{
        background: {OK_BG};
        border-radius: 13px;
    }}
    QFrame#BadgeStopped {{
        background: {STOP_BG};
        border-radius: 13px;
    }}
    QLabel#BadgeTextRunning {{
        background: transparent;
        color: {OK_TEXT};
        font-weight: 700;
        font-size: 9.5pt;
    }}
    QLabel#BadgeTextStopped {{
        background: transparent;
        color: {STOP_TEXT};
        font-weight: 700;
        font-size: 9.5pt;
    }}

    /* ===== Чип стратегии / путь ===== */
    QFrame#Chip {{
        background: {CARD};
        border: 1px solid {CARD_BORDER};
        border-radius: 13px;
    }}
    QLabel#ChipText {{
        background: transparent;
        color: {TEXT2};
        font-size: 9.5pt;
    }}

    /* ===== Поля ввода ===== */
    QLineEdit, QComboBox {{
        background: white;
        border: 1.5px solid {BORDER};
        border-radius: 10px;
        padding: 7px 12px;
        selection-background-color: {ACCENT};
        selection-color: white;
    }}
    QLineEdit:focus, QComboBox:focus {{
        border-color: {ACCENT};
    }}
    QComboBox::drop-down {{
        border: none;
        width: 26px;
    }}

    /* ===== Таблицы и списки ===== */
    QListWidget, QTableWidget, QPlainTextEdit {{
        background: white;
        border: 1.5px solid {CARD_BORDER};
        border-radius: 12px;
        padding: 4px;
        alternate-background-color: #FFF6FA;
    }}
    QListWidget::item {{
        padding: 8px 10px;
        border-radius: 8px;
        margin: 1px 2px;
    }}
    QListWidget::item:selected {{
        background: {ACCENT_SOFT};
        color: {TEXT};
    }}
    QListWidget::item:hover {{
        background: #FFF0F6;
    }}
    QTableWidget {{
        gridline-color: #F6E4EC;
    }}
    QTableWidget::item:selected {{
        background: {ACCENT_SOFT};
        color: {TEXT};
    }}
    QHeaderView::section {{
        background: #FFF3F8;
        color: {TEXT2};
        border: none;
        border-bottom: 1px solid {CARD_BORDER};
        padding: 8px 10px;
        font-weight: 600;
        font-size: 9.5pt;
    }}

    /* ===== Скроллбары ===== */
    QScrollBar:vertical {{
        background: transparent;
        width: 10px;
        margin: 2px;
    }}
    QScrollBar::handle:vertical {{
        background: #F0C3D5;
        border-radius: 5px;
        min-height: 30px;
    }}
    QScrollBar::handle:vertical:hover {{
        background: {ACCENT};
    }}
    QScrollBar:horizontal {{
        background: transparent;
        height: 10px;
        margin: 2px;
    }}
    QScrollBar::handle:horizontal {{
        background: #F0C3D5;
        border-radius: 5px;
        min-width: 30px;
    }}
    QScrollBar::add-line, QScrollBar::sub-line {{
        height: 0;
        width: 0;
    }}
    QScrollBar::add-page, QScrollBar::sub-page {{
        background: transparent;
    }}

    /* ===== Прочее ===== */
    QToolTip {{
        background: {TEXT};
        color: white;
        border: none;
        padding: 6px 9px;
        border-radius: 8px;
        font-size: 9pt;
    }}
    QSplitter::handle {{
        background: transparent;
        width: 2px;
    }}
    QMessageBox QLabel {{
        min-width: 320px;
    }}
    """


# Цвета для иконок
ICON_ACCENT = ACCENT
ICON_TEXT = TEXT
ICON_TEXT2 = TEXT2
ICON_WHITE = "#FFFFFF"
