"""Build the 100x132 (4x) R-77-1 gameplay sprites from the chosen side view.

Source: design/reference/candidates/r77_1/r77_1_longitudinal_views_white.jpg,
the upper-left bright longitudinal profile (nose pointing right). This is the
user-selected side-view outline from reference option 3.

The upper profile is isolated from the pale grid background by its darker /
bluish pixels, cropped, rotated nose-up (CCW 90 degrees), made symmetric about
the missile axis, and resampled to 16x96 px. The resulting white silhouette is
placed on a 100x132 RGBA canvas (4x the former 25x33 missile canvas), centered
on (49.5, 65.5) near the texture pivot (50,66).

The reference's lattice tail fins are edge-on in this side view, so their
natural horizontal bar is only ~1 px thick after scaling. To keep them legible
at 4x art scale, that bar is thickened to 4 px while keeping the same span
and station. Mid-body fins, nose taper, body and boat-tail all come from the
selected side outline. No gray shading and no interior markings.

Glide sprite: opaque pure white body only.
Boost sprite: identical white body + dark-red (#8B0000) tapered exhaust plume
(same two-state convention as the existing missile sprites).

Run: python tools/art/build_r77_1_hd.py
"""

from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
REFERENCE = ROOT / "design" / "reference" / "candidates" / "r77_1" / "r77_1_longitudinal_views_white.jpg"
SPRITE_DIR = ROOT / "assets" / "sprites"
CANVAS_W = 100
CANVAS_H = 132
BODY_W = 16
BODY_H = 96
LEFT = (CANVAS_W - BODY_W) // 2
TOP = (CANVAS_H - BODY_H) // 2
WHITE = (255, 255, 255, 255)
PLUME_RED = (139, 0, 0, 255)


def _extract_upper_profile() -> np.ndarray:
    src = Image.open(REFERENCE).convert("RGB")
    a = np.asarray(src).astype(int)
    r, g, b = a[:, :, 0], a[:, :, 1], a[:, :, 2]
    lum = (r + g + b) / 3.0
    # Missile: shaded body/blue-white highlights/dark fins. The pale grid
    # background is ~226..245 and neutral, so this cleanly excludes it.
    mask = (lum < 205) | ((b - r) > 15)
    # Restrict to the upper-left longitudinal profile, excluding the page
    # border, the lower profile, and the axial end view on the right.
    mask[:20, :] = False
    mask[:, :20] = False
    mask[560:, :] = False
    mask[:, 2950:] = False
    ys, xs = np.where(mask)
    x0, x1, y0, y1 = int(xs.min()), int(xs.max()) + 1, int(ys.min()), int(ys.max()) + 1
    crop = Image.fromarray((mask[y0:y1, x0:x1] * 255).astype("uint8"), "L")
    # Nose was pointing right; CCW 90 makes it point up.
    up = crop.transpose(Image.Transpose.ROTATE_90)
    arr = np.asarray(up) > 128
    # The view is nearly symmetric about the missile axis. Keep the left
    # half and mirror it to a clean even-width symmetric planform.
    h, w = arr.shape
    half = w // 2
    left_half = arr[:, :half]
    return np.concatenate([left_half, left_half[:, ::-1]], axis=1)


def _make_body_mask() -> np.ndarray:
    smooth = _extract_upper_profile()
    small = Image.fromarray((smooth * 255).astype("uint8"), "L").resize(
        (BODY_W, BODY_H), Image.Resampling.BOX
    )
    body = np.asarray(small) >= 128
    # The edge-on lattice tail fins become one full-span bar in this side
    # silhouette. Its raw downsampled thickness is ~1 px; thicken it to
    # 4 px centered on the detected bar so it remains visible at 4x scale.
    widths = body.sum(axis=1)
    max_width = int(widths.max())
    bar_rows = np.where(widths == max_width)[0]
    assert max_width == BODY_W and len(bar_rows) >= 1
    bar_center = int(round(float(bar_rows.mean())))
    center_row = (bar_center - 1, bar_center + 3)  # 4 rows: center-1..center+2
    for y in range(*center_row):
        body[y, :] = True
    mask = np.zeros((CANVAS_H, CANVAS_W), dtype=bool)
    mask[TOP:TOP + BODY_H, LEFT:LEFT + BODY_W] = body
    return mask


def _write_rgba(path: Path, rgba: np.ndarray) -> Image.Image:
    im = Image.fromarray(rgba, "RGBA")
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path)
    return im


def build() -> None:
    body = _make_body_mask()
    glide = np.zeros((CANVAS_H, CANVAS_W, 4), dtype="uint8")
    glide[body] = WHITE
    boost = glide.copy()
    # Same dark-red exhaust plume convention as the 1x AIM-120D sprite.
    # 16 px tall, 4..8 px wide, tapering below the tail (white body ends y=113).
    plume_rows = {
        114: (48, 51), 115: (47, 52), 116: (46, 53), 117: (46, 53),
        118: (46, 53), 119: (47, 52), 120: (47, 52), 121: (48, 51),
        122: (48, 51), 123: (47, 52), 124: (47, 52), 125: (48, 51),
        126: (48, 51), 127: (48, 51), 128: (49, 50), 129: (49, 50),
    }
    for y, (x0, x1) in plume_rows.items():
        for x in range(x0, x1 + 1):
            assert not body[y, x], "plume must start below the white body"
            boost[y, x] = PLUME_RED

    glide_im = _write_rgba(SPRITE_DIR / "r77_1_glide.png", glide)
    boost_im = _write_rgba(SPRITE_DIR / "r77_1_boost.png", boost)
    white_count = int(body.sum())
    red_count = int((boost[:, :, 3] > 0).sum() - white_count)
    assert glide_im.size == boost_im.size == (100, 132)
    assert glide_im.getbbox() == (42, 19, 58, 114), glide_im.getbbox()
    assert boost_im.getbbox() == (42, 19, 58, 130), boost_im.getbbox()
    assert white_count > 0 and red_count > 0
    glide_colors = set(map(tuple, glide.reshape(-1, 4)))
    boost_colors = set(map(tuple, boost.reshape(-1, 4)))
    assert glide_colors == {(0, 0, 0, 0), WHITE}, glide_colors
    assert boost_colors == {(0, 0, 0, 0), WHITE, PLUME_RED}, boost_colors
    print(
        f"R-77-1 HD sprites built: 100x132, white body pixels {white_count}, "
        f"plume pixels {red_count}, glide bbox {glide_im.getbbox()}"
    )


if __name__ == "__main__":
    build()
