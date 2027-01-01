"""Build the 188x188 HD Su-35S gameplay sprite from the saved top reference.

Source: design/reference/candidates/su35s/su35_top_orthographic_wireframe_1080x1080.jpg
Output: assets/sprites/player_su35s.png (188x188 RGBA, pure white + transparent),
nose up, centered on the same pivot as the 188x188 F-35A sprite.

The reference is a generic Su-35 top view: the left half is solid shaded, the
right half is a wireframe overlay, and underwing missiles/rails are mounted.
We take the solid left half, mirror it about the aircraft's centerline, then
replace the leading-edge rows with a clean fitted contour so all stores,
pylons and wingtip rails disappear. The silhouette is scaled to the same
172 px visible height and 118 px visible width, then its left half is mirrored
exactly about the canvas center (x=93.5) so every row is pixel-symmetric.

Interior cutouts are hand-designed 1-bit details in the same style as the HD
F-35A sprite: a long teardrop cockpit and two parallel longitudinal black
tail lines. The earlier slanted vertical-tail wedges were replaced by these
straight lines on user review. There are no central fuselage stripes and no
nozzle openings; the twin engine/tail shapes stay white.

Only white opaque pixels and fully transparent pixels are written. Run with:
    python tools/art/build_su35s_hd.py
"""

from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
REFERENCE = ROOT / "design" / "reference" / "candidates" / "su35s" / "su35_top_orthographic_wireframe_1080x1080.jpg"
OUTPUT = ROOT / "assets" / "sprites" / "player_su35s.png"
CANVAS = 188
VISIBLE_HEIGHT = 172
VISIBLE_WIDTH = 118


def build() -> None:
    src = Image.open(REFERENCE).convert("RGB")
    gray = np.asarray(src).mean(axis=2)
    height, width = gray.shape
    assert (width, height) == (1080, 1080)

    # Mirror the solid left half around this render's centerline. The last 20
    # columns are unused padding and stay out of the bbox.
    mirrored = np.zeros_like(gray, dtype=bool)
    for x in range(1060):
        sx = x if x <= 529 else 1059 - x
        mirrored[:, x] = gray[:, sx] < 205

    # Clean the leading edge rows where underwing stores/pylons touch the wing.
    # x-left boundary anchors measured from the main aircraft component only;
    # between anchors it is linearly interpolated, which also bridges the
    # store-merged rows. Everything outside the fitted symmetric span is erased.
    anchors = {
        500: 444, 510: 439, 520: 435, 530: 424, 540: 413, 550: 401,
        560: 389, 570: 378, 580: 366, 590: 354, 600: 342, 610: 331,
        620: 319, 630: 307, 640: 295, 650: 284, 660: 273, 670: 261,
        680: 249, 690: 237, 700: 225, 710: 214, 720: 202, 730: 191,
        740: 180, 745: 174, 749: 170,
    }
    anchor_y = sorted(anchors)
    anchor_x = [anchors[y] for y in anchor_y]
    clean = mirrored.copy()
    for y in range(510, 750):
        left_ref = int(round(float(np.interp(y, anchor_y, anchor_x))))
        clean[y, :] = False
        clean[y, left_ref:1059 - left_ref + 1] = True

    # Scale the whole planform to 172 px high and center it like the F-35A.
    mask_img = Image.fromarray((clean * 255).astype("uint8"), "L")
    bbox = mask_img.getbbox()
    assert bbox == (169, 8, 891, 1071), bbox
    crop = mask_img.crop(bbox)
    small = crop.resize((VISIBLE_WIDTH, VISIBLE_HEIGHT), Image.Resampling.BOX)
    # 64 keeps the pointed nose/tail antialias coverage at the full 172 px
    # height after the horizontal BOX resample to 118 px.
    sampled = np.asarray(small) >= 64
    h = sampled.shape[0]
    assert h == VISIBLE_HEIGHT
    left = (CANVAS - VISIBLE_WIDTH) // 2
    top = (CANVAS - h) // 2
    mask = np.zeros((CANVAS, CANVAS), dtype=bool)
    half = VISIBLE_WIDTH // 2
    left_half = sampled[:, :half]
    mask[top:top + h, left:left + half] = left_half
    mask[top:top + h, left + half:left + VISIBLE_WIDTH] = left_half[:, ::-1]

    cuts = np.zeros_like(mask)
    # Long teardrop bubble canopy; symmetric around the canvas center (93.5).
    canopy = {
        28: 1, 29: 2, 30: 2, 31: 3, 32: 3, 33: 4, 34: 4, 35: 4, 36: 4,
        37: 5, 38: 5, 39: 5, 40: 5, 41: 5, 42: 5, 43: 5, 44: 5, 45: 5,
        46: 5, 47: 5, 48: 5, 49: 5, 50: 5, 51: 5, 52: 5, 53: 5, 54: 5,
        55: 4, 56: 4, 57: 4, 58: 4, 59: 3, 60: 3, 61: 2, 62: 1,
    }
    for y, half_width in canopy.items():
        for x in range(94 - half_width, 94 + half_width):
            cuts[y, x] = True

    # Two parallel longitudinal tail lines (replaced the earlier slanted
    # vertical-tail wedges on user review 2026-12-31; then moved outboard and
    # lower on the same day, then moved inward by 2 px each). Both are 2 px
    # wide, vertical from y=132..156, at x=80..81 and x=106..107, mirrored
    # exactly about x=93.5.
    for y in range(132, 157):
        for x in [80, 81]:
            cuts[y, x] = True
            cuts[y, 187 - x] = True

    visible = mask & ~cuts
    rgba = np.zeros((CANVAS, CANVAS, 4), dtype="uint8")
    rgba[visible] = (255, 255, 255, 255)
    result = Image.fromarray(rgba, "RGBA")
    assert np.array_equal(visible, visible[:, ::-1]), "Su-35S silhouette/cutouts must be pixel-symmetric about x=93.5"
    assert result.getbbox() == (35, 8, 153, 180), result.getbbox()
    assert set(result.getdata()) == {(0, 0, 0, 0), (255, 255, 255, 255)}
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    result.save(OUTPUT)
    print(f"Su-35S HD sprite built: {OUTPUT} {result.size} bbox {result.getbbox()} pixels {int(visible.sum())}")


if __name__ == "__main__":
    build()
