# -*- coding: utf-8 -*-
"""Постобработка маскота (assets/ghost_src.png -> ghost_512/ghost/ghost_small).

Что делает скрипт (по ТЗ на маскота):
  1. Чистит alpha-канал: обнуляет шумовые полупрозрачные пиксели (alpha < 8),
     оставляет только крупную связную область призрака.
  2. Перекрашивает внешний контур призрака в чёткий розовый цвет
     (глаза и рот остаются тёмными — они не касаются внешнего контура).
  3. Добавляет мягкую розовую тень под призраком.
  4. Выравнивает bounding box: обрезка по видимому содержимому + одинаковый
     паддинг со всех сторон, квадратный холст.
  5. Сохраняет три размера: ghost_512.png (512), ghost.png (256), ghost_small.png (96).

Запуск:  .venv/bin/python tools/make_mascot.py
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "ZapretCuteGUI" / "assets" / "ghost_src.png"
OUT_DIR = ROOT / "ZapretCuteGUI" / "assets"

CRISP_PINK = np.array([232, 84, 132], dtype=float)  # #E85484 — контур
SHADOW_TINT = (196, 118, 150)  # мягкая розоватая тень

ALPHA_NOISE = 8  # ниже — шум
SPAN_FRAC = 0.30  # тёмная компонента шире/выше этого от размера призрака — контур
PAD_FRAC = 0.035  # паддинг bbox


def clean_alpha(im: Image.Image) -> Image.Image:
    arr = np.array(im)
    a = arr[:, :, 3]
    a[a < ALPHA_NOISE] = 0
    arr[:, :, 3] = a
    return Image.fromarray(arr, "RGBA")


def keep_main_component(im: Image.Image) -> Image.Image:
    arr = np.array(im)
    sil = arr[:, :, 3] > 0
    lab, n = ndimage.label(sil, structure=np.ones((3, 3)))
    if n <= 1:
        return im
    sizes = ndimage.sum(sil, lab, range(1, n + 1))
    biggest = int(np.argmax(sizes)) + 1
    keep = lab == biggest
    arr[~keep, 3] = 0
    return Image.fromarray(arr, "RGBA")


def recolor_outline(im: Image.Image) -> Image.Image:
    """Крупные тёмные компоненты (внешний контур) -> чёткий розовый.

    Глаза и рот — компактные тёмные пятна внутри тела, они не перекрашиваются.
    """
    arr = np.array(im).astype(float)
    a = arr[:, :, 3]
    lum = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]
    dark = (lum < 130) & (a > 100)

    sil = a > 0
    ys, xs = np.where(sil)
    ghost_span = max(ys.max() - ys.min(), xs.max() - xs.min())
    lab, n = ndimage.label(dark, structure=np.ones((3, 3)))
    for idx in range(1, n + 1):
        comp = lab == idx
        cys, cxs = np.where(comp)
        span = max(cys.max() - cys.min(), cxs.max() - cxs.min())
        if span < SPAN_FRAC * ghost_span:
            continue  # глаза / рот — компактные, не трогаем
        cl = lum[comp]
        # лёгкая модуляция яркости, чтобы контур не выглядел плоским
        factor = np.clip(0.82 + 0.36 * (cl / 130.0), 0.82, 1.18)[:, None]
        arr[comp, :3] = np.clip(CRISP_PINK * factor, 0, 255)
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def add_soft_shadow(im: Image.Image) -> Image.Image:
    """Мягкая розовая тень под призраком (композитится под содержимое)."""
    arr = np.array(im)
    sil = (arr[:, :, 3] > 0).astype(float)
    soft = ndimage.gaussian_filter(sil, sigma=26.0)
    soft = np.roll(soft, shift=24, axis=0)  # сдвиг вниз
    soft[:24] = 0.0
    alpha = np.clip(soft * 95.0, 0, 95).astype(np.uint8)

    shadow = np.zeros_like(arr)
    shadow[:, :, 0] = SHADOW_TINT[0]
    shadow[:, :, 1] = SHADOW_TINT[1]
    shadow[:, :, 2] = SHADOW_TINT[2]
    shadow[:, :, 3] = alpha

    base = Image.fromarray(shadow, "RGBA")
    return Image.alpha_composite(base, im)


def crop_square_with_padding(im: Image.Image) -> Image.Image:
    arr = np.array(im)
    ys, xs = np.where(arr[:, :, 3] > 0)
    y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max()
    h, w = y1 - y0 + 1, x1 - x0 + 1
    side = int(max(h, w) * (1 + 2 * PAD_FRAC))
    cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(im, (side // 2 - cx, side // 2 - cy))
    return canvas


def main() -> int:
    if not SRC.exists():
        print(f"нет исходника: {SRC}")
        return 1

    im = Image.open(SRC).convert("RGBA")
    im = clean_alpha(im)
    im = keep_main_component(im)
    im = recolor_outline(im)
    im = add_soft_shadow(im)
    im = crop_square_with_padding(im)

    for size, name in ((512, "ghost_512.png"), (256, "ghost.png"), (96, "ghost_small.png")):
        out = im.resize((size, size), Image.LANCZOS)
        path = OUT_DIR / name
        out.save(path, optimize=True)
        print(f"сохранено {path.relative_to(ROOT)} {size}x{size}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
