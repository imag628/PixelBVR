# Fusion Pixel Font (缝合像素字体)

- Upstream: https://github.com/TakWolf/fusion-pixel-font
- Latest upstream release checked for this preview: 2026.11.10
- License: SIL Open Font License 1.1 (see `OFL.txt`; copyright TakWolf and contributors)
- Font files in this directory were taken from the Fontsource npm packages
  `@fontsource/fusion-pixel-8px-proportional-sc@6.0.0` and
  `@fontsource/fusion-pixel-10px-proportional-sc@6.0.0` (OFL-1.1):

| File | Role in the game |
|---|---|
| `fusion-pixel-8px-proportional-sc-latin.woff2` | A — Latin/digits (primary UI font) |
| `fusion-pixel-8px-proportional-sc-extra.woff2` | Last-resort symbol fallback from A |
| `fusion-pixel-10px-proportional-sc-extra.woff2` | B — Simplified Chinese fallback |
| `fusion-pixel-10px-proportional-sc-latin.woff2` | B Latin punctuation fallback |

`scripts/ui_font.gd` composes them as one FontFile: A Latin is the base font,
`[B extra, B Latin, A extra]` are the fallbacks, with antialiasing, hinting,
subpixel positioning and mipmaps disabled for crisp pixels. The Fontsource
packages are subset WOFF2 distributions of the upstream font; keep `OFL.txt`
with the font files when redistributing.
