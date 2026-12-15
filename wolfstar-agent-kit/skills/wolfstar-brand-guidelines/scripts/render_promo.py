"""Render a WolfStar Promo-register card (post / video scene / OG) to PNG and HTML.

Follows references/promo-playbook.md: Base + radial Glow background, logo row,
eyebrow, big Inter Bold title, short description, one Phosphor hero icon on the
right, domain footer. Layout is defined on the 1200x630 grid and scaled for the
other formats.

    python3 render_promo.py --format og --eyebrow "Moderation · v7" --title "/note" \
        --desc "Add a private moderation note.|The member isn't notified." \
        --icon note-pencil --out note.png

    --desc uses "|" for line breaks. --label adds the uppercase "RELEASE PREVIEW"
    style label bottom-left (video scenes, which carry no domain footer).
    --footer defaults to wolfstar.rocks (blog covers: blog.wolfstar.rocks).

Needs: playwright + Chromium (for PNG), npm (to fetch @phosphor-icons/core once).
Without Chromium it still writes the HTML.
"""
from __future__ import annotations

import argparse
import html
import shutil
import subprocess
import sys
import tarfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from brand import LOGO_DIR, PROMO, PROMO_FORMATS  # noqa: E402

PHOSPHOR_VERSION = "2.1.1"
CACHE = Path.home() / ".cache" / "wolfstar-brand" / f"phosphor-{PHOSPHOR_VERSION}"


def phosphor_svg(name: str, weight: str = "fill") -> str:
    """Return the SVG text of a Phosphor icon (downloads the package once via npm)."""
    root = CACHE / "package" / "assets"
    if not root.exists():
        CACHE.mkdir(parents=True, exist_ok=True)
        subprocess.run(["npm", "pack", f"@phosphor-icons/core@{PHOSPHOR_VERSION}", "--silent"],
                       cwd=CACHE, check=True, capture_output=True)
        tgz = next(CACHE.glob("phosphor-icons-core-*.tgz"))
        with tarfile.open(tgz) as t:
            t.extractall(CACHE, filter="data")
    fname = f"{name}-{weight}.svg" if weight != "regular" else f"{name}.svg"
    path = root / weight / fname
    if not path.exists():
        raise SystemExit(f"Phosphor icon not found: {path.name} (browse {root / weight})")
    return path.read_text()


def build_html(fmt: str, eyebrow: str, title: str, desc: str, icon: str, footer: str,
               label: str | None, weight: str) -> str:
    w, h = PROMO_FORMATS[fmt]
    scale = w / 1200
    logo = (LOGO_DIR / "wolfstar-badge-circle.svg").read_text()
    hero = phosphor_svg(icon, weight).replace("<svg ", f'<svg fill="{PROMO["accent"]}" width="100%" height="100%" ', 1)
    desc_html = "<br>".join(html.escape(x.strip()) for x in desc.split("|")) if desc else ""
    label_html = f'<div class="label">{html.escape(label.upper())}</div>' if label else ""
    p = PROMO
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
html,body{{margin:0;background:{p['base']}}}
.stage{{width:{w}px;height:{h}px;overflow:hidden}}
.card{{width:1200px;height:{round(h / scale)}px;transform:scale({scale});transform-origin:0 0;position:relative;
 font-family:Inter,Geist,Arial,sans-serif;color:{p['text']};
 background:radial-gradient(60% 80% at 78% 50%,{p['glow']} 0%,{p['base']} 70%)}}
.col{{position:absolute;left:78px;top:24%;width:640px}}
.logo{{display:flex;align-items:center;gap:11px;font-weight:700;font-size:20px}}
.logo svg{{width:37px;height:37px}}
.eyebrow{{margin-top:22px;color:{p['eyebrow']};font-size:18px;font-weight:700;letter-spacing:.02em}}
h1{{margin:10px 0 0;font-size:{88 if len(title) < 14 else 64}px;line-height:1.05;font-weight:700;letter-spacing:-.02em}}
p{{margin:18px 0 0;color:{p['body']};font-size:26px;line-height:1.35;font-weight:400}}
.hero{{position:absolute;right:115px;top:50%;transform:translateY(-50%);width:236px;height:236px}}
.foot{{position:absolute;left:78px;bottom:52px;color:{p['muted']};font-size:17px}}
.label{{position:absolute;left:78px;bottom:52px;color:{p['accent']};font-size:13px;font-weight:700;letter-spacing:.08em}}
</style></head><body><div class="stage"><div class="card">
<div class="col"><div class="logo">{logo}<span>WolfStar</span></div>
<div class="eyebrow">{html.escape(eyebrow)}</div><h1>{html.escape(title)}</h1>
{f'<p>{desc_html}</p>' if desc_html else ''}</div>
<div class="hero">{hero}</div>
{f'<div class="foot">{html.escape(footer)}</div>' if footer else ''}{label_html}
</div></div></body></html>"""


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--format", choices=list(PROMO_FORMATS), default="og")
    ap.add_argument("--eyebrow", required=True)
    ap.add_argument("--title", required=True)
    ap.add_argument("--desc", default="")
    ap.add_argument("--icon", default="star", help="Phosphor icon name, e.g. note-pencil, shield-check, browser")
    ap.add_argument("--weight", default="fill", choices=["thin", "light", "regular", "bold", "fill", "duotone"])
    ap.add_argument("--footer", default=None, help="domain bottom-left; default wolfstar.rocks, none when --label is set")
    ap.add_argument("--label", default=None, help='e.g. "Release preview"')
    ap.add_argument("--out", default="wolfstar-promo.png")
    a = ap.parse_args()

    if a.footer is None:
        a.footer = "" if a.label else "wolfstar.rocks"
    out = Path(a.out).resolve()
    page = out.with_suffix(".html")
    page.write_text(build_html(a.format, a.eyebrow, a.title, a.desc, a.icon, a.footer, a.label, a.weight))
    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        print(f"HTML written to {page} (install playwright for PNG)")
        return
    w, h = PROMO_FORMATS[a.format]
    with sync_playwright() as pw:
        browser = pw.chromium.launch()
        tab = browser.new_page(viewport={"width": w, "height": h})
        tab.goto(page.as_uri())
        tab.wait_for_timeout(300)
        tab.screenshot(path=str(out))
        browser.close()
    print(f"{out} ({w}x{h}) and {page}")


if __name__ == "__main__":
    if shutil.which("npm") is None:
        print("warning: npm not found; Phosphor icons can't be fetched", file=sys.stderr)
    main()
