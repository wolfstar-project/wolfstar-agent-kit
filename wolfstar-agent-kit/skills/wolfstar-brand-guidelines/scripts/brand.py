"""WolfStar brand constants and small helpers.

Import from any Python tool (python-pptx, matplotlib, Pillow, reportlab):

    import sys; sys.path.insert(0, "<skill>/scripts")
    from brand import PRODUCT, PROMO, rgb, FONTS, series_colors, matplotlib_style, install_fonts

    RGBColor(*rgb(PRODUCT["blurple"]))   # python-pptx
    plt.style.use(matplotlib_style())    # matplotlib

Run `python3 brand.py` to print the palettes.
"""
from __future__ import annotations

import shutil
import subprocess
from pathlib import Path

SKILL_DIR = Path(__file__).resolve().parent.parent
FONT_DIR = SKILL_DIR / "assets" / "fonts"
LOGO_DIR = SKILL_DIR / "assets" / "logos"

# Product register: dashboard, docs, embeds, product decks (dark-first).
PRODUCT = {
    "blurple": "#5865F2",
    "blurple_hover": "#4752C4",
    "blurple_active": "#3C45A5",
    "wolf_red": "#FF0000",
    "wolf_red_deep": "#AC2222",
    "bg_app": "#18191C",
    "surface_rail": "#202225",
    "surface_base": "#2B2D31",
    "surface_raised": "#313338",
    "surface_input": "#383A40",
    "border_default": "#404249",
    "border_strong": "#4F555C",
    "text_primary": "#DBDEE1",
    "text_secondary": "#B5BBC0",
    "text_muted": "#99AAB5",
    "text_link": "#00A8FC",
    "white": "#FFFFFF",
    "success": "#3BA55C",
    "warning": "#FAA61A",
    "danger": "#ED4245",
    "offline": "#80848E",
    "stream": "#593695",
}

PRODUCT_LIGHT = {
    "bg_app": "#F2F3F5",
    "surface_base": "#FFFFFF",
    "surface_input": "#EBEDEF",
    "border_default": "#E0E1E5",
    "text_primary": "#060607",
    "text_secondary": "#4E5058",
    "text_muted": "#80848E",
    "text_link": "#006CE7",
}

SPECTRUM = ["#FD0000", "#FC8B00", "#FEE400", "#119E0B", "#0644B2", "#C12EDB"]

# Promo register: announcement cards, OG images, social posts, promo videos.
PROMO = {
    "base": "#0B0B0D",
    "glow": "#451723",
    "accent": "#FFADBA",
    "text": "#FFF6F8",
    "eyebrow": "#FF7F8D",
    "body": "#E3D8DE",
    "muted": "#BEAFB8",
    "panel": "#181119",
    "divider": "#382733",
}

FONTS = {
    "display": ["Geist", "Inter", "Arial"],
    "body": ["Geist", "Inter", "Arial"],
    "mono": ["Geist Mono", "Menlo", "Consolas", "Courier New"],
    "promo": ["Inter", "Geist", "Arial"],
}

PROMO_FORMATS = {"post": (2400, 1200), "video": (1920, 960), "og": (1200, 630)}


def rgb(hex_color: str) -> tuple[int, int, int]:
    """'#5865F2' -> (88, 101, 242). Alpha digits, if any, are ignored."""
    h = hex_color.lstrip("#")
    return tuple(int(h[i : i + 2], 16) for i in (0, 2, 4))  # type: ignore[return-value]


def contrast(fg: str, bg: str) -> float:
    """WCAG contrast ratio between two hex colors."""

    def lum(c: str) -> float:
        def ch(v: int) -> float:
            v = v / 255
            return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4

        r, g, b = rgb(c)
        return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)

    a, b = lum(fg), lum(bg)
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)


def series_colors(n: int) -> list[str]:
    """Chart series order: Blurple first, then status colors, then spectrum."""
    base = [PRODUCT["blurple"], PRODUCT["success"], PRODUCT["warning"], PRODUCT["danger"],
            "#C12EDB", "#00A8FC", "#FC8B00", "#FF73FA"]
    return [base[i % len(base)] for i in range(n)]


def matplotlib_style() -> dict:
    """rcParams for a dark Product-register chart."""
    return {
        "figure.facecolor": PRODUCT["bg_app"],
        "axes.facecolor": PRODUCT["surface_base"],
        "axes.edgecolor": PRODUCT["border_default"],
        "axes.labelcolor": PRODUCT["text_secondary"],
        "axes.titlecolor": PRODUCT["text_primary"],
        "axes.grid": True,
        "grid.color": PRODUCT["border_default"],
        "grid.linewidth": 0.6,
        "xtick.color": PRODUCT["text_secondary"],
        "ytick.color": PRODUCT["text_secondary"],
        "text.color": PRODUCT["text_primary"],
        "font.family": "sans-serif",
        "font.sans-serif": FONTS["body"] + ["DejaVu Sans"],
        "axes.prop_cycle": __import__("cycler").cycler(color=series_colors(8)),
        "legend.frameon": False,
    }


def install_fonts() -> Path:
    """Copy the bundled Geist / Geist Mono TTFs to ~/.fonts and refresh the cache."""
    dest = Path.home() / ".fonts"
    dest.mkdir(exist_ok=True)
    for f in FONT_DIR.glob("*.ttf"):
        shutil.copy2(f, dest / f.name)
    if shutil.which("fc-cache"):
        subprocess.run(["fc-cache", "-f", str(dest)], check=False, capture_output=True)
    return dest


if __name__ == "__main__":
    for name, pal in (("PRODUCT", PRODUCT), ("PRODUCT_LIGHT", PRODUCT_LIGHT), ("PROMO", PROMO)):
        print(name)
        for k, v in pal.items():
            print(f"  {k:16} {v}  rgb{rgb(v)}")
    print("Promo text on base:", round(contrast(PROMO["text"], PROMO["base"]), 2))
