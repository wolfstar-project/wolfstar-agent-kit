# WolfStar Product tokens

Generated from `assets/tokens/tokens.json` (the Wolfstar Design System). CSS variable = `--<name>` in `assets/tokens/tokens.css`. Dark (`default`) is the primary theme; `light` applies under `[data-theme="light"]`.

## Contents

- Color (brand, graphite, status, spectrum, semantic)
- Typography
- Spacing & layout
- Radius
- Shadow
- Motion
- Component conventions

### Brand

| token                 | dark (default) | light |
| --------------------- | -------------- | ----- |
| `wolf-blurple`        | `#5865f2`      | `—`   |
| `wolf-blurple-hover`  | `#4752c4`      | `—`   |
| `wolf-blurple-active` | `#3c45a5`      | `—`   |
| `wolf-blurple-soft`   | `#5865f21f`    | `—`   |
| `wolf-red`            | `#ff0000`      | `—`   |
| `wolf-red-deep`       | `#ac2222`      | `—`   |
| `wolf-black`          | `#000000`      | `—`   |
| `white`               | `#ffffff`      | `—`   |

### Graphite ramp

| token     | dark (default) | light |
| --------- | -------------- | ----- |
| `ink-900` | `#18191c`      | `—`   |
| `ink-800` | `#202225`      | `—`   |
| `ink-700` | `#2b2d31`      | `—`   |
| `ink-600` | `#313338`      | `—`   |
| `ink-500` | `#383a40`      | `—`   |
| `ink-400` | `#404249`      | `—`   |
| `ink-300` | `#4f555c`      | `—`   |
| `ink-200` | `#99aab5`      | `—`   |
| `ink-100` | `#b5bbc0`      | `—`   |
| `ink-050` | `#dbdee1`      | `—`   |

### Status & feedback

| token            | dark (default) | light |
| ---------------- | -------------- | ----- |
| `status-online`  | `#3ba55c`      | `—`   |
| `status-idle`    | `#faa61a`      | `—`   |
| `status-dnd`     | `#ed4245`      | `—`   |
| `status-offline` | `#80848e`      | `—`   |
| `status-stream`  | `#593695`      | `—`   |
| `success`        | `#3ba55c`      | `—`   |
| `warning`        | `#faa61a`      | `—`   |
| `danger`         | `#ed4245`      | `—`   |
| `info`           | `#5865f2`      | `—`   |

### Spectrum & boost (artwork only)

| token             | dark (default) | light |
| ----------------- | -------------- | ----- |
| `spectrum-red`    | `#fd0000`      | `—`   |
| `spectrum-orange` | `#fc8b00`      | `—`   |
| `spectrum-yellow` | `#fee400`      | `—`   |
| `spectrum-green`  | `#119e0b`      | `—`   |
| `spectrum-blue`   | `#0644b2`      | `—`   |
| `spectrum-purple` | `#c12edb`      | `—`   |
| `boost-pink`      | `#ff73fa`      | `—`   |
| `boost-mauve`     | `#e090a9`      | `—`   |
| `boost-violet`    | `#c37cdc`      | `—`   |

### Semantic aliases (use these in UI)

| token            | dark (default)               | light       |
| ---------------- | ---------------------------- | ----------- |
| `bg-app`         | `#18191c` (`{ink-900}`)      | `#f2f3f5`   |
| `surface-rail`   | `#202225` (`{ink-800}`)      | `#e3e5e8`   |
| `surface-base`   | `#2b2d31` (`{ink-700}`)      | `#ffffff`   |
| `surface-raised` | `#313338` (`{ink-600}`)      | `#ffffff`   |
| `surface-input`  | `#383a40` (`{ink-500}`)      | `#ebedef`   |
| `surface-hover`  | `#ffffff0a`                  | `#00000008` |
| `surface-active` | `#ffffff14`                  | `#00000012` |
| `border-subtle`  | `#ffffff0d`                  | `#0000000d` |
| `border-default` | `#404249` (`{ink-400}`)      | `#e0e1e5`   |
| `border-strong`  | `#4f555c` (`{ink-300}`)      | `#c4c9ce`   |
| `text-primary`   | `#dbdee1` (`{ink-050}`)      | `#060607`   |
| `text-secondary` | `#b5bbc0` (`{ink-100}`)      | `#4e5058`   |
| `text-muted`     | `#99aab5` (`{ink-200}`)      | `#80848e`   |
| `text-link`      | `#00a8fc`                    | `#006ce7`   |
| `text-on-brand`  | `#ffffff` (`{white}`)        | `#ffffff`   |
| `focus-ring`     | `#5865f2` (`{wolf-blurple}`) | `—`         |

## Typography

Families:

- `display`: "Geist", "Whitney", -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif
- `body`: "Geist", "Whitney", -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif
- `legacy`: "Whitney", "Geist", -apple-system, sans-serif
- `mono`: "Geist Mono", ui-monospace, "SF Mono", Menlo, Consolas, monospace

| style        | size | extra  |
| ------------ | ---- | ------ |
| `fs-display` | 44px |        |
| `fs-h1`      | 32px |        |
| `fs-h2`      | 24px |        |
| `fs-h3`      | 20px |        |
| `fs-title`   | 16px |        |
| `fs-body`    | 15px |        |
| `fs-sm`      | 14px |        |
| `fs-label`   | 12px | 0.04em |
| `fs-xs`      | 11px |        |

fontWeight: `fw-regular` 400, `fw-medium` 500, `fw-semibold` 600, `fw-bold` 700

lineHeight: `lh-tight` 1.1, `lh-snug` 1.25, `lh-normal` 1.4, `lh-relaxed` 1.6

letterSpacing: `ls-tight` -0.02em, `ls-normal` 0, `ls-wide` 0.08em

## Spacing & layout

| token           | value   |
| --------------- | ------- |
| `space-0`       | `0`     |
| `space-1`       | `4px`   |
| `space-2`       | `8px`   |
| `space-3`       | `12px`  |
| `space-4`       | `16px`  |
| `space-5`       | `20px`  |
| `space-6`       | `24px`  |
| `space-8`       | `32px`  |
| `space-10`      | `40px`  |
| `space-12`      | `48px`  |
| `space-16`      | `64px`  |
| `rail-width`    | `72px`  |
| `sidebar-width` | `240px` |
| `header-height` | `48px`  |

## Radius

| token         | value   |
| ------------- | ------- |
| `radius-xs`   | `3px`   |
| `radius-sm`   | `5px`   |
| `radius-md`   | `8px`   |
| `radius-lg`   | `12px`  |
| `radius-xl`   | `16px`  |
| `radius-pill` | `999px` |
| `radius-rail` | `24px`  |

## Shadow

| token           | value                                                                           |
| --------------- | ------------------------------------------------------------------------------- |
| `shadow-low`    | `0 1px 0 rgba(0,0,0,0.2), 0 1.5px 0 rgba(0,0,0,0.05), 0 2px 0 rgba(0,0,0,0.05)` |
| `shadow-medium` | `0 4px 4px rgba(0,0,0,0.16)`                                                    |
| `shadow-high`   | `0 8px 16px rgba(0,0,0,0.24)`                                                   |
| `shadow-modal`  | `0 0 0 1px rgba(0,0,0,0.15), 0 8px 24px rgba(0,0,0,0.45)`                       |
| `shadow-glow`   | `0 0 0 3px #5865f21f`                                                           |

## Motion

| token           | value                           |
| --------------- | ------------------------------- |
| `ease-standard` | `cubic-bezier(0.3, 0, 0.2, 1)`  |
| `ease-out`      | `cubic-bezier(0.16, 1, 0.3, 1)` |
| `dur-fast`      | `100ms`                         |
| `dur-base`      | `170ms`                         |
| `dur-slow`      | `250ms`                         |

## Component conventions

The design system ships React primitives with a NuxtUI-compatible API (`color` + `variant` + `size`). When rebuilding them elsewhere (Vue/Nuxt UI, plain HTML), keep these specs:

- **Button** — colors primary (Blurple) · gray · red · green · amber; variants solid · outline · soft · ghost · link; heights xs 28 · sm 32 · md 38 · lg 44 · xl 50px; radius 5px; hover darkens the fill; `loading` swaps the label for a spinner.
- **Badge** — small rounded pill for status/labels/counts ("ONLINE", "NEW", boost tier); colors primary · gray · red · green · amber · pink; variants solid · outline · soft · subtle; optional status dot.
- **Card** — 8px radius; variants solid (surface fill + hairline border + `shadow-low`) · subtle (flat) · outline; `interactive` lifts 2px with `shadow-high`; `accent` adds a 3px Blurple top keyline; optional header/footer slots with dividers.
- **Input / Switch** — `surface-input` fill, `border-default`, 5px radius, Blurple focus halo (`shadow-glow`).
- **Avatar** — circular, NuxtUI sizes xs…3xl, optional presence chip in status colors.
- **ServerPill** — 48px server icon in the 72px rail; circle → squircle on hover/active plus a white selection pip on the left edge; tooltip on hover.
- **Tag** — tinted soft fill for roles/labels.
- **ProfileBadge / ServerBadge** — flat multicolor Discord-style badge art (17 profile badges, 15 server/boost crests). These live in the design-system artifact, not in this skill; ask for them if needed rather than drawing look-alikes.

Dashboard layout (the brand's core product surface): 72px server rail → 240px management sidebar (Overview, Modules, AutoMod, Roles, Audit Log, Members) → fluid content panel; 48px header. Sections that have no real design yet get an honest placeholder, not invented UI.
