# -*- coding: utf-8 -*-
"""Главное окно (ui_main.py) — дашборд Zapret 2 — Cute DPI Bypass.

Верхняя шапка: заголовок + бейдж статуса + активная стратегия.
Центральная колонка: белые карточки «Статус», «Управление», «Автозапуск»,
«Навигация». Справа — отдельная карточка маскота (фикс. ширина 260px).
"""

from __future__ import annotations

from pathlib import Path

from PySide6.QtCore import QSize, QTimer
from PySide6.QtWidgets import (
    QFileDialog,
    QFrame,
    QHBoxLayout,
    QLabel,
    QMainWindow,
    QMessageBox,
    QPushButton,
    QSizePolicy,
    QVBoxLayout,
    QWidget,
)

from ZapretCuteGUI.config import Settings, WINDOW_TITLE
from ZapretCuteGUI.core import paths, strategies
from ZapretCuteGUI.core.autostart import set_autostart
from ZapretCuteGUI.core.process import ZapretController
from ZapretCuteGUI.ui import icons as I
from ZapretCuteGUI.ui.mascot import MascotCard
from ZapretCuteGUI.ui.widgets import (
    Card,
    NavTile,
    PathPill,
    StatusBadge,
    ToggleRow,
)

MIN_WIDTH = 1000
MIN_HEIGHT = 680


class MainWindow(QMainWindow):
    """Главное окно приложения."""

    def __init__(self) -> None:
        super().__init__()
        self.setWindowTitle(WINDOW_TITLE)
        self.setMinimumSize(MIN_WIDTH, MIN_HEIGHT)
        self.resize(1060, 720)

        self.settings = Settings()
        self.controller = ZapretController(self)
        self.zapret_dir: Path | None = paths.find_zapret_dir(self.settings.zapret_dir)

        self._win_strategies = None
        self._win_picker = None
        self._win_lists = None

        self._build_ui()
        self.controller.stateChanged.connect(self._on_state_changed)
        self._apply_state(self.controller.running)

        # авто-обновление статуса (жив ли winws)
        self._timer = QTimer(self)
        self._timer.setInterval(2500)
        self._timer.timeout.connect(self.controller.refresh)
        self._timer.start()

        # защита вместе с приложением
        if self.settings.autostart_protection and self.zapret_dir is not None:
            self._start()

    # ---------- UI ----------
    def _build_ui(self) -> None:
        root = QWidget()
        root.setObjectName("AppRoot")
        self.setCentralWidget(root)
        outer = QVBoxLayout(root)
        outer.setContentsMargins(14, 12, 14, 12)
        outer.setSpacing(12)

        outer.addWidget(self._build_header())

        body = QHBoxLayout()
        body.setSpacing(12)

        # — центральная колонка —
        column = QVBoxLayout()
        column.setSpacing(10)
        column.addWidget(self._build_status_card())
        column.addWidget(self._build_control_card())
        column.addWidget(self._build_autostart_card())
        column.addWidget(self._build_nav_card())
        column.addStretch(1)
        body.addLayout(column, 1)

        # — карточка маскота (фикс. ширина, не наезжает на элементы) —
        self.mascot = MascotCard()
        body.addWidget(self.mascot)

        outer.addLayout(body, 1)

    def _build_header(self) -> QFrame:
        header = QFrame()
        header.setObjectName("Card")
        lay = QHBoxLayout(header)
        lay.setContentsMargins(16, 8, 14, 8)
        lay.setSpacing(12)

        icon = QLabel()
        icon.setPixmap(I.svg_pixmap("shield", "#F2568D", 28))
        lay.addWidget(icon)

        title = QLabel(WINDOW_TITLE)
        title.setObjectName("AppTitle")
        lay.addWidget(title)
        lay.addStretch(1)

        self.chip_strategy = QFrame()
        self.chip_strategy.setObjectName("Chip")
        chip_lay = QHBoxLayout(self.chip_strategy)
        chip_lay.setContentsMargins(12, 5, 12, 5)
        chip_lay.setSpacing(6)
        chip_icon = QLabel()
        chip_icon.setPixmap(I.svg_pixmap("bolt", "#F2568D", 16))
        chip_lay.addWidget(chip_icon)
        self.chip_label = QLabel("Стратегия: —")
        self.chip_label.setObjectName("ChipText")
        self.chip_label.setStyleSheet("font-weight: 600;")
        chip_lay.addWidget(self.chip_label)
        lay.addWidget(self.chip_strategy)

        self.badge = StatusBadge()
        self.badge.setRunning(False)
        lay.addWidget(self.badge)

        return header

    def _build_status_card(self) -> Card:
        card = Card("Статус", "info")
        self.big_status = QLabel("Защита остановлена")
        self.big_status.setObjectName("BigStatus")
        card.body.addWidget(self.big_status)

        row = QHBoxLayout()
        row.setSpacing(8)
        lbl = QLabel("Активная стратегия:")
        lbl.setObjectName("SubText")
        row.addWidget(lbl)
        self.strategy_label = QLabel(self.settings.active_strategy or "—")
        self.strategy_label.setStyleSheet("font-weight: 700;")
        row.addWidget(self.strategy_label)
        row.addStretch(1)
        card.body.addLayout(row)

        self.path_pill = PathPill()
        self._update_path_pill()
        card.body.addWidget(self.path_pill)
        return card

    def _build_control_card(self) -> Card:
        card = Card("Управление", "power")
        row = QHBoxLayout()
        row.setSpacing(12)

        self.btn_start = QPushButton("Запустить")
        self.btn_start.setObjectName("AccentButton")
        self.btn_start.setIcon(I.svg_icon("play", "#FFFFFF", 20))
        self.btn_start.setIconSize(QSize(20, 20))
        self.btn_start.setMinimumHeight(46)
        self.btn_start.setSizePolicy(QSizePolicy.Expanding, QSizePolicy.Fixed)
        self.btn_start.clicked.connect(self._start)

        self.btn_stop = QPushButton("Остановить")
        self.btn_stop.setObjectName("SecondaryButton")
        self.btn_stop.setIcon(I.svg_icon("stop", "#B03A6B", 20))
        self.btn_stop.setIconSize(QSize(20, 20))
        self.btn_stop.setMinimumHeight(46)
        self.btn_stop.setSizePolicy(QSizePolicy.Expanding, QSizePolicy.Fixed)
        self.btn_stop.clicked.connect(self._stop)

        row.addWidget(self.btn_start, 1)  # равная ширина
        row.addWidget(self.btn_stop, 1)
        card.body.addLayout(row)
        return card

    def _build_autostart_card(self) -> Card:
        card = Card("Автозапуск", "windows")

        self.toggle_windows = ToggleRow(
            "Автозапуск с Windows",
            "ZapretCuteGUI будет стартовать вместе с системой",
            self.settings.autostart_windows,
        )
        self.toggle_windows.on_change(self._on_autostart_windows)
        card.body.addWidget(self.toggle_windows)

        self.toggle_protection = ToggleRow(
            "Запускать защиту при старте",
            "Активная стратегия запустится вместе с приложением",
            self.settings.autostart_protection,
        )
        self.toggle_protection.on_change(self._on_autostart_protection)
        card.body.addWidget(self.toggle_protection)
        return card

    def _build_nav_card(self) -> Card:
        card = Card("Навигация", "grid")
        row = QHBoxLayout()
        row.setSpacing(12)

        tiles = [
            ("Стратегии", "grid", self._open_strategies),
            ("Подбор стратегий", "target", self._open_picker),
            ("Списки доменов", "list", self._open_lists),
            ("Сменить папку zapret", "folder", self._change_folder),
        ]
        for text, icon, handler in tiles:
            tile = NavTile(text, icon)
            tile.clicked.connect(handler)
            row.addWidget(tile, 1)  # одинаковые плитки
        card.body.addLayout(row)
        return card

    # ---------- состояние ----------
    def _update_path_pill(self) -> None:
        if self.zapret_dir is not None:
            self.path_pill.setPath(str(self.zapret_dir))
        else:
            self.path_pill.setPath("Папка zapret не найдена — выберите её в разделе навигации")

    def _apply_state(self, running: bool) -> None:
        name = self.controller.strategy or self.settings.active_strategy or "—"
        self.badge.setRunning(running)
        if running:
            self.big_status.setText("Защита работает")
            self.big_status.setStyleSheet("color: #178A54;")
        else:
            self.big_status.setText("Защита остановлена")
            self.big_status.setStyleSheet("color: #3B2A33;")
        self.strategy_label.setText(name)
        self.chip_label.setText(f"Стратегия: {name}")
        self.chip_label.setToolTip(f"Активная стратегия: {name}")
        self.btn_start.setEnabled(not running)
        self.btn_stop.setEnabled(running)
        self.mascot.set_running(running)

    def _on_state_changed(self, running: bool, name: str) -> None:
        self._apply_state(running)

    # ---------- действия ----------
    def _active_strategy(self):
        name = self.settings.active_strategy
        if self.zapret_dir is None:
            return None
        found = strategies.find(self.zapret_dir, name)
        if found is None:
            all_st = strategies.scan(self.zapret_dir)
            found = all_st[0] if all_st else None
        return found

    def _start(self) -> None:
        if self.zapret_dir is None:
            QMessageBox.warning(
                self,
                "Папка zapret не найдена",
                "Выберите распакованную папку zapret (кнопка «Сменить папку zapret»).",
            )
            return
        st = self._active_strategy()
        if st is None:
            QMessageBox.warning(self, "Нет стратегий", "В папке zapret не найдено .bat-стратегий.")
            return
        if self.controller.start(st.name, st.path):
            self.settings.active_strategy = st.name

    def _stop(self) -> None:
        self.controller.stop()

    def _on_autostart_windows(self, enabled: bool) -> None:
        self.settings.autostart_windows = enabled
        ok, message = set_autostart(enabled)
        if not ok:
            QMessageBox.warning(self, "Автозапуск", message)

    def _on_autostart_protection(self, enabled: bool) -> None:
        self.settings.autostart_protection = enabled

    def _change_folder(self) -> None:
        start_dir = str(self.zapret_dir) if self.zapret_dir else ""
        chosen = QFileDialog.getExistingDirectory(
            self, "Выберите распакованную папку zapret", start_dir
        )
        if not chosen:
            return
        candidate = Path(chosen)
        if not paths.is_zapret_dir(candidate):
            QMessageBox.warning(
                self,
                "Это не папка zapret",
                "В выбранной папке нет .bat-стратегий, lists/ или bin/.",
            )
            return
        self.settings.zapret_dir = str(candidate)
        self.zapret_dir = candidate
        self._update_path_pill()
        st = self._active_strategy()
        if st is not None:
            self.settings.active_strategy = st.name
            self._apply_state(self.controller.running)
        QMessageBox.information(self, "Папка обновлена", f"Папка zapret:\n{candidate}")

    # ---------- разделы ----------
    def raise_main(self) -> None:
        self.show()
        self.raise_()
        self.activateWindow()

    def _open_strategies(self) -> None:
        from ZapretCuteGUI.ui.ui_strategies import StrategiesWindow  # noqa: PLC0415

        if self._win_strategies is None:
            self._win_strategies = StrategiesWindow(self)
            self._win_strategies.strategyActivated.connect(self._set_active_strategy)
            self._win_strategies.runRequested.connect(self._run_strategy)
        self._win_strategies.reload()
        self._win_strategies.show()
        self._win_strategies.raise_()
        self._win_strategies.activateWindow()

    def _open_picker(self) -> None:
        from ZapretCuteGUI.ui.ui_picker import PickerWindow  # noqa: PLC0415

        if self._win_picker is None:
            self._win_picker = PickerWindow(self)
            self._win_picker.runRequested.connect(self._run_strategy)
        self._win_picker.show()
        self._win_picker.raise_()
        self._win_picker.activateWindow()

    def _open_lists(self) -> None:
        from ZapretCuteGUI.ui.ui_lists import ListsWindow  # noqa: PLC0415

        if self._win_lists is None:
            self._win_lists = ListsWindow(self)
        self._win_lists.reload()
        self._win_lists.show()
        self._win_lists.raise_()
        self._win_lists.activateWindow()

    def _set_active_strategy(self, name: str) -> None:
        self.settings.active_strategy = name
        self._apply_state(self.controller.running)

    def _run_strategy(self, name: str) -> None:
        self._set_active_strategy(name)
        if self.controller.running:
            self.controller.stop()
        self._start()
        self.raise_main()
