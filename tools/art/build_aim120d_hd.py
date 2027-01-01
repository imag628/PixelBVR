"""Build AIM-120D 100x132 (4x) white sprites from the extracted War Thunder silhouette.

Reference (copied into the project from the other session's final render):
    design/reference/aim120d_rot45_silhouette.png
This is a 2000x400 black-background / pure-white orthographic render of the
retail War Thunder AIM-120D model rolled 45 degrees around its longitudinal
axis, nose pointing right. Only the reference image is used here; the game's
original files were never modified.

Processing:
  * threshold the pure-white mask, crop to its 1836x224 white bounds;
  * rotate 90 degrees CCW so the nose points up;
  * fill per-row hairline gaps/seams from the mesh silhouette;
  * mirror the left half about the missile axis (224 px -> symmetric 224 px);
  * downsample to 12x96 (the silhouette's natural proportion: a much slimmer
    body than R-77-1) and centre it in a 100x132 canvas.

Two states follow the same convention as R-77-1:
  aim_120d_glide.png : pure white body only (480 opaque pixels)
  aim_120d_boost.png : same body + 16 px dark-red #8B0000 exhaust plume

Run: python tools/art/build_aim120d_hd.py
"""

from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
REFERENCE = ROOT / "design" / "reference" / "aim120d_rot45_silhouette.png"
SPRITE_DIR = ROOT / "assets" / "sprites"
CANVAS_W = 100
CANVAS_H = 132
BODY_W = 12
BODY_H = 96
LEFT = (CANVAS_W - BODY_W) // 2
TOP = (CANVAS_H - BODY_H) // 2
WHITE = (255, 255, 255, 255)
PLUME_RED = (139, 0, 0, 255)


def _make_body_mask() -> np.ndarray:
    src = np.asarray(Image.open(REFERENCE).convert("L"))
    mask = src > 128
    ys, xs = np.where(mask)
    assert (int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())) == (82, 88, 1917, 311)
    crop = Image.fromarray((mask[ys.min():ys.max() + 1, xs.min():xs.max() + 1] * 255).astype("uint8"), "L")
    # Nose was pointing right; CCW 90 makes it point up.
    up = np.asarray(crop.transpose(Image.Transpose.ROTATE_90)) > 128
    assert up.shape == (1836, 224), up.shape
    # Fill the hairline internal gaps/seams per row (silhouette is one solid
    # missile at this angle; gaps are render/mesh seams, not outer space).
    filled = up.copy()
    for y in range(filled.shape[0]):
        row_xs = np.where(filled[y])[0]
        if len(row_xs):
            filled[y, row_xs.min():row_xs.max() + 1] = True
    # Exact left/right symmetry about the missile axis.
    half = filled.shape[1] // 2
    left_half = filled[:, :half]
    symmetric = np.concatenate([left_half, left_half[:, ::-1]], axis=1)
    small = Image.fromarray((symmetric * 255).astype("uint8"), "L").resize(
        (BODY_W, BODY_H), Image.Resampling.BOX
    )
    body = np.asarray(small) >= 128
    # Keep the real proportion (224/1836 ~= 12/96) and require a 2px-wide nose,
    # a 4px-wide body, and 12px fin spans at the mid-body and tail.
    widths = body.sum(axis=1)
    assert int(widths.max()) == BODY_W
    assert int(body[0].sum()) == 0 and int(body[1].sum()) == 2
    assert int(body[95].sum()) == BODY_W
    mask = np.zeros((CANVAS_H, CANVAS_W), dtype=bool)
    mask[TOP:TOP + BODY_H, LEFT:LEFT + BODY_W] = body
    return mask


def build() -> None:
    body = _make_body_mask()
    glide = np.zeros((CANVAS_H, CANVAS_W, 4), dtype="uint8")
    glide[body] = WHITE
    boost = glide.copy()
    # Same dark-red tapered plume as R-77-1, below the white tail (ends y=113).
    plume_rows = {
        114: (48, 51), 115: (47, 52), 116: (46, 53), 117: (46, 53),
        118: (46, 53), 119: (47, 52), 120: (47, 52), 121: (48, 51),
        122: (48, 51), 123: (47, 52), 124: (47, 52), 125: (48, 51),
        126: (48, 51), 127: (48, 51), 128: (49, 50), 129: (49, 50),
    }
    for y, (x0, x1) in plume_rows.items():
        for x in range(x0, x1 + 1):
            assert not body[y, x]
            boost[y, x] = PLUME_RED

    SPRITE_DIR.mkdir(parents=True, exist_ok=True)
    glide_im = Image.fromarray(glide, "RGBA")
    boost_im = Image.fromarray(boost, "RGBA")
    glide_im.save(SPRITE_DIR / "aim_120d_glide.png")
    boost_im.save(SPRITE_DIR / "aim_120d_boost.png")
    white_count = int(body.sum())
    red_count = int((boost[:, :, 3] > 0).sum()) - white_count
    assert glide_im.size == boost_im.size == (100, 132)
    assert glide_im.getbbox() == (44, 19, 56, 114), glide_im.getbbox()
    assert boost_im.getbbox() == (44, 19, 56, 130), boost_im.getbbox()
    assert white_count == 480 and red_count == 82
    assert set(map(tuple, glide.reshape(-1, 4))) == {(0, 0, 0, 0), WHITE}
    assert set(map(tuple, boost.reshape(-1, 4))) == {(0, 0, 0, 0), WHITE, PLUME_RED}
    print(f"AIM-120D HD sprites built: 100x132, white body pixels {white_count}, plume pixels {red_count}, bbox {glide_im.getbbox()}")


if __name__ == "__main__":
    build()
