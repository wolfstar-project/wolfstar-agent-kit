# WolfStar Promo Playbook

Source: Figma file "WolfStar — Announcement Designs", pages "WolfStar · Promo Playbook" (frame "LEGGIMI · Tutorial promozionale WolfStar") and "📢 Announcement Templates". The playbook's motto: **from a new feature to a promo** — every post and video uses the same design; duplicate, write, export.

## Contents

1. Palette and type
2. Formats
3. Card layout (post / OG / blog)
4. Video storyboard (4 scenes, 20 s)
5. Export workflows
6. Pre-publish checklist

## 1. Palette and type

| Role    | Hex       | Use                                                 |
| ------- | --------- | --------------------------------------------------- |
| Base    | `#0B0B0D` | Background of every card and scene                  |
| Glow    | `#451723` | Radial glow layer behind content, fading into Base  |
| Accent  | `#FFADBA` | Small highlights, format/dimension labels           |
| Text    | `#FFF6F8` | Titles, the "WolfStar" name                         |
| Eyebrow | `#FF7F8D` | Category label ("Moderation · v7"), chapter numbers |
| Body    | `#E3D8DE` | Description text                                    |
| Muted   | `#BEAFB8` | Footer domain, secondary notes                      |
| Panel   | `#181119` | Boxes/cards inside documentation layouts            |
| Divider | `#382733` | 1px separators                                      |

Type: **Inter** — Bold for titles, Regular for body text. Nothing else.

The background is three layers: Base fill → "Glow · fondo" radial gradient (Glow → Base) → "Terreno" texture raster on top. When you can't reuse the Figma raster, reproduce Base + radial Glow only; don't invent a texture.

The older "Announcement Templates" page used pure red `#FF0000` + black; the approved palette above supersedes it for new work, but the layout of those templates is still the reference for 1200×630 cards.

## 2. Formats

| Format          | Size        | Use                                                           |
| --------------- | ----------- | ------------------------------------------------------------- |
| Master post     | 2400 × 1200 | Social posts (X, Bluesky, Discord) about a command or feature |
| Video scene     | 1920 × 960  | Each of the 4 scenes of a promo video                         |
| OG / blog cover | 1200 × 630  | blog.wolfstar.rocks posts, announcements, link previews       |

All are 2:1-ish landscape; design at these exact sizes.

## 3. Card layout (post, OG, blog)

Message on the left, one Phosphor icon on the right. From the 2400×1200 master (scale proportionally for other sizes):

- **Logo row** top-left at ~(154, 169): WolfStar logo instance (63px; ≈37px on 1200×630) + the word "WolfStar" in Text color beside it. Templates for 1200×630 use an uppercase "WOLFSTAR" eyebrow instead.
- **Eyebrow / category** below (~y 332): e.g. "Moderation · v7", "v7 · Announcement" — Eyebrow color, often a pill on 1200×630.
- **Title** (~y 385, up to ~1280px wide): the feature or command, e.g. `/note`, "Announcing WolfStar v7". Inter Bold, very large, Text color.
- **Description** (~y 570, max ~1210px): 1–2 short lines, e.g. "Add a private moderation note. The member isn't notified." Body color, Inter Regular.
- **Hero icon** right side (~x 1622, ~406px square on the master; ~235px on 1200×630): a single Phosphor icon tinted Accent (assets in Figma: Note Pencil, Chat Circle Dots, Browser) — pick the one that matches the feature. Outside Figma, get icons from `@phosphor-icons/core` on npm; `scripts/render_promo.py` does this for you.
- **Footer** bottom-left (~y 1004): `wolfstar.rocks` (or `blog.wolfstar.rocks` on blog covers) in Muted.
- Content column starts at x≈154 on 2400 wide (≈78 on 1200 wide). Keep generous left alignment; nothing centered except the closing video scene.

Blog template text slots map to front-matter: eyebrow = category pill, title = `frontmatter.title`, subtitle = `frontmatter.description`.

Recipe: duplicate MASTER POST → replace label, title, description and icon → export.

## 4. Video storyboard — four scenes, 20 seconds

Example release: guided bot setup → member verification → final message. Each scene is a 1920×960 frame using the same layers and names (so Smart Animate can match them).

| #   | Time        | Scene         | Content                                                                                                                                                                                                                                                          |
| --- | ----------- | ------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 01  | 00–04 s     | Opening       | A promise to the viewer. Logo and title readable on the first frame. E.g. eyebrow "Two WolfStar updates", title "A better first day on Discord."                                                                                                                 |
| 02  | 04–09.5 s   | The bot       | Show the command (e.g. `/setup`). Explain the action and its benefit, no feature lists. Eyebrow "WolfStar v7.2.0 · Discord bot", title "Set up in Discord.", body "Run /setup to choose modules, channels and roles.", side label "GUIDED SETUP" under the icon. |
| 03  | 09.5–15.5 s | The dashboard | Change icon and message: explain the dashboard flow. Eyebrow "wolfstar.rocks v0.20.0 · Dashboard", title "Welcome new members.", side label "MEMBER VERIFICATION".                                                                                               |
| 04  | 15.5–20 s   | Closing       | Keep brand, versions and domain in view. One CTA only. Centered: logo (84px), title "A smoother start. For everyone.", line "WolfStar v7.2.0 · wolfstar.rocks v0.20.0", then "wolfstar.rocks".                                                                   |

Every scene carries a small "RELEASE PREVIEW" label bottom-left (uppercase) while the release isn't out. Titles break over two short lines.

Test the rhythm in Figma Prototype: duplicate the VIDEO frames and keep the same layer names so transitions can match layers between scenes. `scripts/render_promo.py --format video --label "Release preview"` renders a still for scenes 01–03.

## 5. Export workflows

Figma is for designing and testing the rhythm; the final master is produced elsewhere.

- **Basic: Figma → video editor.** Export scenes at 1× as PNG; to animate layers separately, export them individually and assemble in the editor.
- **WolfStar promo workflow: Figma → HTML/CSS → MP4.** Rebuild the layers in HTML/CSS and animate with explicit timings (the scene table above), then render to MP4. Preferred, because the timing is exact and reproducible.

## 6. Pre-publish checklist

- Version numbers, command names and release status are correct (bot `vX.Y.Z`, dashboard `wolfstar.rocks vX.Y.Z`; "RELEASE PREVIEW" only if not yet released; say "Announcement", not "Release", when nothing has shipped).
- Every title is readable on the first frame / at thumbnail size.
- One CTA, one domain.
- Audio (for videos) checked.
- English copy, no Unicode emoji.
