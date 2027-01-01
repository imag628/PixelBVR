"""Build the 188x188 HD F-35A gameplay sprite from the saved top reference.

Source: design/reference/f35_top_reference.jpg (nose pointing left).
Output: assets/sprites/player_f35.png (188x188 RGBA, pure white + transparent),
nose up, centered on the same pivot as the old 47x47 canvas. The old 47x47
manual pixel sprite is preserved at tools/art/source_1x/player_f35_47.png.

The outline is extracted from the reference silhouette, rotated nose-up,
centered on the 188 canvas, then made symmetric. Fine panel/nozzle/tail
cutouts come from dark reference detail behind the cockpit (mirrored), while
the canopy is a hand-cleaned teardrop cutout. No grayscale/AA: only white
opaque pixels and fully transparent pixels are written.

Run with a Python that has Pillow and numpy:
    python tools/art/build_f35a_hd.py
Do not run this after later hand edits unless you intend to regenerate it from
the reference.
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
REFERENCE = ROOT / "design" / "reference" / "f35_top_reference.jpg"
OUTPUT = ROOT / "assets" / "sprites" / "player_f35.png"
CANVAS = 188
VISIBLE_HEIGHT = 172


def build():
    src = Image.open(REFERENCE).convert("RGB")
    rgb = np.asarray(src)
    # Foreground: any pixel away from the white background.
    raw = rgb.min(axis=2) < 248
    mask_img = Image.fromarray((raw * 255).astype("uint8"), "L").rotate(-90, expand=True)
    bbox = mask_img.getbbox()
    assert bbox is not None
    crop = mask_img.crop(bbox)

    width = round(crop.width * VISIBLE_HEIGHT / crop.height)
    small = crop.resize((width, VISIBLE_HEIGHT), Image.Resampling.BOX)
    silhouette = np.asarray(small) >= 128
    # Symmetrize the reference-extracted silhouette, then fill tiny interior
    # gaps (<=3 px) created by bright highlights on the original render.
    silhouette = silhouette | silhouette[:, ::-1].copy()
    for y in range(silhouette.shape[0]):
        xs = np.where(silhouette[y])[0]
        for a, b in zip(xs[:-1], xs[1:]):
            if 1 < b - a <= 3:
                silhouette[y, a + 1:b] = True

    left = (CANVAS - width) // 2
    top = (CANVAS - VISIBLE_HEIGHT) // 2
    mask = np.zeros((CANVAS, CANVAS), dtype=bool)
    mask[top:top + VISIBLE_HEIGHT, left:left + width] = silhouette

    # Dark reference detail provides fine panel/tail/nozzle cutouts behind the
    # cockpit. Mirror it so both sides of the one-bit art match.
    rotated_rgb = src.rotate(-90, expand=True)
    # The mask crop is in the rotated frame; use the same crop bbox there.
    ref_crop = rotated_rgb.crop(bbox).resize((width, VISIBLE_HEIGHT), Image.Resampling.LANCZOS)
    base = Image.new("RGB", (CANVAS, CANVAS), (0, 0, 0))
    base.paste(ref_crop, (left, top))
    gray = np.asarray(base.convert("L"))
    yy, xx = np.indices(mask.shape)
    inner = np.asarray(
        Image.fromarray((mask * 255).astype("uint8"), "L").filter(ImageFilter.MinFilter(7))
    ) > 0
    auto_detail = (yy >= 55) & (yy <= 176) & (gray < 150)
    auto_detail = auto_detail | auto_detail[:, ::-1]
    cuts = auto_detail & inner
    # User review 2026-12-30: the central rear fuselage was too busy—remove the
    # black central channel / U-shaped nozzle detail inside the circled area.
    # Keep the outer wing-root strokes, tail-fin wedges and the other cutouts.
    central_cleanup = (yy >= 90) & (yy <= 160) & (xx >= 84) & (xx <= 103)
    cuts[central_cleanup] = False

    # Hand-cleaned teardrop canopy (symmetric around the 188 canvas center).
    canopy = {
        25: 1, 26: 1, 27: 2, 28: 2, 29: 3, 30: 3, 31: 4, 32: 4, 33: 5, 34: 5,
        35: 6, 36: 6, 37: 6, 38: 6, 39: 6, 40: 6, 41: 6, 42: 6, 43: 5, 44: 5,
        45: 5, 46: 4, 47: 4, 48: 4, 49: 3, 50: 3, 51: 2, 52: 2, 53: 1,
    }
    for y, half_width in canopy.items():
        for x in range(94 - half_width, 94 + half_width):
            cuts[y, x] = True

    visible = mask & ~cuts
    rgba = np.zeros((CANVAS, CANVAS, 4), dtype="uint8")
    rgba[visible] = (255, 255, 255, 255)
    result = Image.fromarray(rgba, "RGBA")
    assert result.size == (188, 188)
    assert result.getbbox() == (35, 8, 153, 180), result.getbbox()
    assert set(result.getdata()) == {(0, 0, 0, 0), (255, 255, 255, 255)}
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    result.save(OUTPUT)
    print(f"F-35A HD sprite built: {OUTPUT} {result.size} visible bbox {result.getbbox()}")


if __name__ == "__main__":
    build()
