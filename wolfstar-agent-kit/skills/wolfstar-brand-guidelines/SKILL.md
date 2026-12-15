---
name: wolfstar-brand-guidelines
description: 'Apply the WolfStar brand (wolf logo, colors, Geist and Inter type, voice) to anything that should look or sound like WolfStar: the Discord bot, the wolfstar.rocks dashboard, blog.wolfstar.rocks, release or announcement graphics, OG images, social posts, promo videos, slides, docs, READMEs, and Discord embeds. Use when WolfStar, Staryl, or a WolfStar release is involved and the output has visual or copy styling, even if the request only says on-brand, stile WolfStar, or colori del brand.'
argument-hint: '[output: card, slides, UI, embed, doc] [product | promo]'
license: MIT
---

# WolfStar Brand Styling

WolfStar is an open-source, Discord-native project for server management (moderation, automation, audit logging). Personality: **technical, friendly, a little feral** — a wolf howling at a star.

The brand has **two visual registers**. Pick one before you design; never mix their palettes in one piece.

| Register    | Use for                                                                                              | Look                                                                                            |
| ----------- | ---------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| **Product** | Dashboard UI, web app, docs, READMEs, Discord embeds, slides about the product, anything interactive | Discord-grade graphite dark, Blurple `#5865F2` as the one interactive color, Geist type         |
| **Promo**   | Release/announcement cards, OG images, social posts, promo videos, blog covers                       | Near-black with a deep rose glow, rose accent `#FFADBA`, Inter Bold/Regular, Phosphor hero icon |

If unsure: a thing people _use_ → Product; a thing people _see in a feed_ → Promo.

## Logo

Assets live in `assets/logos/`. Copy them; never redraw or approximate the wolf.

- `wolfstar-badge-circle.svg` — white wolf on a black circle. Default avatar / app icon / small sizes.
- `wolfstar-icon-squircle.png` — white wolf on a black rounded square (250px). Discord/server icon.
- `wolfstar-mark-white.svg` / `wolfstar-mark-black.svg` — bare wolf head, for dark / light grounds.
- `wolfstar-wordmark-white.png` / `wolfstar-wordmark-black.png` — wolf + "Wolfstar" lockup, for dark / light grounds.

Rules: the logo is high-contrast black & white; the only permitted color on it is wolf-red `#FF0000` as an occasional accent. Keep clear space ≥ ½ the mark's height. In running text the name is **WolfStar** (capital S); the wordmark artwork itself is set "Wolfstar" — don't retype it, use the file. In Promo cards the logo sits top-left with the word "WolfStar" beside it (see `references/promo-playbook.md`).

## Colors

### Product register (from the WolfStar Design System)

- **Blurple** `#5865F2` — the single brand/interactive color (primary buttons, links-as-actions, focus ring, selection). Hover `#4752C4`, active `#3C45A5`, soft fill `#5865F21F`.
- **Wolf-red** `#FF0000` — sparing accent only: the logo, pride moments. Deep variant `#AC2222`. Never for errors (use danger `#ED4245`).
- **Graphite ramp (dark-first)**: app bg `#18191C` → rail `#202225` → surface `#2B2D31` → raised `#313338` → input `#383A40`; borders `#404249` / `#4F555C`; hairline `#FFFFFF0D`.
- **Text on dark**: primary `#DBDEE1`, secondary `#B5BBC0`, muted `#99AAB5`, link `#00A8FC`, on-brand `#FFFFFF`.
- **Status**: online/success `#3BA55C`, idle/warning `#FAA61A`, dnd/danger `#ED4245`, offline `#80848E`, streaming `#593695`.
- **Spectrum** (badge/boost art and celebratory bars only): `#FD0000` `#FC8B00` `#FEE400` `#119E0B` `#0644B2` `#C12EDB`; boost `#FF73FA` `#E090A9` `#C37CDC`.
- **Light theme** exists for white surfaces (bg `#F2F3F5`, surface `#FFFFFF`, text `#060607` / `#4E5058`) — use only when the host is light.

Full token list with light values, spacing, radii, shadows, motion: `references/product-tokens.md`. Ready-made CSS variables + `@font-face`: `assets/tokens/tokens.css` (raw: `assets/tokens/tokens.json`).

### Promo register (from Figma "WolfStar · Promo Playbook" — the approved palette)

- **Base** `#0B0B0D` — background of every card/scene.
- **Glow** `#451723` — the radial rose glow behind content (gradient into Base).
- **Accent** `#FFADBA` — highlights, dimension labels, small emphasis.
- **Text** `#FFF6F8` — titles and the "WolfStar" name.
- Supporting values seen in the playbook: eyebrow/label coral `#FF7F8D`, body text `#E3D8DE`, muted/footer `#BEAFB8`, panel `#181119`, divider `#382733`.

All promo text pairs pass WCAG AA on Base (lowest: muted `#BEAFB8` at 9.4:1).

### Contrast rules that apply everywhere

- Blurple `#5865F2` on the dark app bg is only 3.8:1 — fine for fills, icons and large text, **not** for small body text. White on Blurple is 4.6:1 (OK for button labels).
- Wolf-red on near-black is ~4.4–5.2:1 — use it at 18px+ or as a shape, not for small text.
- Don't tell states apart by hue alone; status dots also get a label.

## Typography

| Use                          | Font                      | Notes                                                                       |
| ---------------------------- | ------------------------- | --------------------------------------------------------------------------- |
| Product UI + headings        | **Geist** 400/500/600/700 | Large sizes get `-0.02em` tracking                                          |
| IDs, counts, durations, code | **Geist Mono**            | Snowflakes, `1,204 members`, `10m`                                          |
| Promo cards & videos         | **Inter**                 | Bold for titles, Regular for body (per Promo Playbook)                      |
| Legacy fallback              | Whitney                   | Discord's old face; not bundled (proprietary) — keep it only in font stacks |

Fallbacks: Geist → `-apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif`; Geist Mono → `ui-monospace, "SF Mono", Menlo, Consolas, monospace`; Inter → Arial/Helvetica.

Geist and Geist Mono TTFs (SIL OFL, license in `assets/fonts/OFL.txt`) are in `assets/fonts/` — install or embed them for PPTX/PDF/image work (`fc-cache` after copying to `~/.fonts`). Inter is on Google Fonts.

Product type scale (px): display 44 · h1 32 · h2 24 · h3 20 · title 16 · body 15 · sm 14 · label 12 (700, UPPERCASE, `0.04em`) · xs 11. Line heights 1.1 / 1.25 / 1.4 / 1.6.

## Voice and copy

- Second person, direct, action-first: "Manage every server." "Block unsolicited invites." Talk to the server owner about _their_ community; refer to WolfStar/AutoMod in the third person.
- Title Case for product/section names (AutoMod, Audit Log); UPPERCASE for small eyebrows (`SERVER SETTINGS`, `RELEASE PREVIEW`); sentence case for descriptions.
- Plain and confident, never corporate. Buttons are short verbs ("Save changes", "Invite", "Kick").
- Numbers and IDs in Geist Mono; thousands with commas (1,204).
- **No Unicode emoji** in UI chrome, labels or marketing. Only the custom emoji in `assets/emoji/` (`:staryl:` star, `:stella:` shooting star, `:baddie:` angry face), used inline like Discord custom emoji.
- Public copy (announcements, cards, GitHub) is in English. Versions are written `v7`, `v7.2.0`; the web app is `wolfstar.rocks vX.Y.Z`; the blog domain is `blog.wolfstar.rocks`.

## Shape, depth, motion (Product)

- Strict 4px spacing grid (4, 8, 12, 16, 20, 24, 32, 40, 48, 64). Layout: 72px server rail, 240px sidebar, 48px header.
- Radius: 5px controls (Discord-tight), 8px cards, 12px modals, pill 999px; signature server-icon morph from circle to squircle on hover/active (`--radius-rail`).
- Flat solid graphite surfaces — **no gradients in chrome**. Gradients appear only inside brand/badge art and Promo backgrounds.
- Cards: surface fill + 1px hairline border + low shadow; interactive cards lift 2px; optional 3px Blurple top keyline.
- Hover darkens filled controls (never lightens). Motion is snappy, no bounce: `cubic-bezier(.3,0,.2,1)`, 100–250ms.
- Icons are filled, Discord-emoji-style glyphs, not thin strokes. Promo hero icons are Phosphor.

Avoid: blue-purple AI gradients, glassmorphism, emoji bullets, left-border accent cards, stock photography in product UI.

## Applying the brand by output type

- **HTML / web**: link or inline `assets/tokens/tokens.css` and use its variables (`var(--wolf-blurple)`, `var(--surface-base)`, `var(--font-display)`…). Dark theme is the default; put `data-theme="light"` on a wrapper for light.
- **Slides (pptx / Slides artifact)**: Product register on graphite (`#18191C` / `#2B2D31`) for product decks; Promo register for launch/hype decks. Geist for headings and body; one accent per slide. `scripts/brand.py` exposes the palettes as RGB tuples for python-pptx (`RGBColor(*PRODUCT["blurple"])`).
- **Charts**: graphite background, Blurple for the primary series, then status green/amber/red, then spectrum colors; gridlines `#404249`; labels `#B5BBC0`. `scripts/brand.py` has `series_colors()` and a `matplotlib_style()` helper.
- **Announcement / OG / social / video**: follow `references/promo-playbook.md` (sizes, layout, scene timings, export checklist). For a standard card, run `scripts/render_promo.py` instead of hand-building it — it outputs the PNG plus the HTML to tweak, e.g. `python3 scripts/render_promo.py --format og --eyebrow "v7 · Announcement" --title "Announcing WolfStar v7" --desc "Coming soon." --icon star --footer blog.wolfstar.rocks --out og.png`.
- **Discord embeds**: embed color Blurple `0x5865F2` (or `0xFF0000` for brand moments); no emoji in titles; versions in code spans.
- **Documents (docx/pdf/README)**: light pages are fine — black text `#060607`, Blurple for links/accents, wordmark-black in the header.

## Reference files

- `references/product-tokens.md` — every Product token (dark + light), spacing, radius, shadow, motion, component conventions. Read when building UI.
- `references/promo-playbook.md` — Promo formats (2400×1200 post, 1920×960 video scenes, 1200×630 OG/blog), layer recipe, storyboard, export workflow, pre-publish checklist. Read for any announcement/marketing graphic.
- `scripts/brand.py` — palettes as hex/RGB, font stacks, contrast check, chart style, `install_fonts()`.
- `scripts/render_promo.py` — renders Promo cards (post 2400×1200, video scene 1920×960, OG 1200×630) to PNG + HTML with a Phosphor hero icon.

Sources: the "Wolfstar Design System" artifact (tokens, components, README) and the Figma file "WolfStar — Announcement Designs" (pages "📢 Announcement Templates" and "WolfStar · Promo Playbook"). If those sources change, update this skill rather than improvising new values.
