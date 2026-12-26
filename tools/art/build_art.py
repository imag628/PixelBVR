"""Build PixelBVR's palette-exact player fighter, exhaust frames and missile.

Run with a Python that has Pillow:
    python tools/art/build_art.py

Outputs (all paths relative to the project root):
  assets/sprites/player_f35.png            47x47 RGBA, opaque white + transparent
  assets/sprites/player_f35_exhaust.png    5 frames, 17x32 each, transparent/white
  assets/sprites/missile_boost.png         25x33 RGBA, white body + dark-red boost flame
  assets/sprites/missile_glide.png         25x33 RGBA, same body without flame
  design/player_f35_closeup.png            8x close-up on black
  design/player_f35_exhaust_stages.png     5 exhaust lengths beside the fighter, 4x
  design/missile_states.png                boost (left) and glide (right), 12x
  design/missile_size_comparison.png       fighter + missile at the same 10x scale

Design notes
------------
* The silhouette is a hand-cleaned, slightly simplified 1-bit reduction of the
  planform in the user's top-view F-35 reference (saved at design/reference/).
  The reference was rotated nose-up for the sprite; no grey, logo or markings
  are copied. Fine slits that disappeared at the small on-screen size were
  removed so the canopy, intake shoulders and single tail keep reading clearly.
* Canvas is 47x47 with the nose at the top. The aircraft occupies rows 2..44
  and at most columns 9..37 (29 x 43 px). The sprite is never redrawn at a
  lower resolution: the scene's Camera2D zoom (0.8) is the only thing that
  makes it look small inside the 3200x1800 world.
* Single-engine exhaust is a separate 5-frame horizontal strip. Frame 0 is
  empty; 1..4 grow from a small cruise flicker to a long afterburner plume.
  The future throttle system will only need to select a frame.
* There is no background art. The game clears to #000000.
* Missile: same top-down nose-up convention as the fighter. Canvas 25x33, pivot at
  the body centre; visible body 17 px long with 7 px tail-fin span, a small dark
  sensor/seam cutout, and a single tail flame. Boost adds only #8B0000 red flame
  rows; glide uses the identical body with no flame. Both textures share size and
  pivot, so the future missile code only needs to swap textures.
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PLANE_SIZE = 47
PLANE_CENTER = 23
EXHAUST_W, EXHAUST_H = 17, 32
EXHAUST_CX = 8
MISSILE_W, MISSILE_H = 25, 33
MISSILE_CX = 12
WHITE = (255, 255, 255, 255)
DARK_RED = (139, 0, 0, 255)
EXHAUST_STAGES = [
    [],                                      # 0: idle / no visible flame
    [1, 1, 0, 0],                            # 1: minimum cruise flicker
    [1, 2, 2, 1, 1, 0, 0],                   # 2: medium power
    [1, 2, 2, 3, 2, 2, 1, 1, 2, 2, 1, 1, 0, 0],  # 3: afterburner
    [1, 2, 2, 3, 2, 2, 1, 1, 2, 2, 3, 2, 2, 1, 1, 1, 0, 1, 0, 0],  # 4: max
]
def build_fighter():
    """Return a 47x47 RGBA image. White or transparent only, nose up."""
    px = [[0] * PLANE_SIZE for _ in range(PLANE_SIZE)]

    def fill(y, left, right):
        for x in range(left, right + 1):
            px[y][x] = 1

    def cut(x, y):
        px[y][x] = 0

    # Planform: nose, long chined forebody, cropped swept wings, tail fork.
    spans = {
        2: (23, 23), 3: (23, 23), 4: (22, 24), 5: (22, 24), 6: (22, 24),
        7: (22, 24), 8: (22, 24), 9: (22, 24), 10: (21, 25), 11: (21, 25),
        12: (21, 25), 13: (21, 25), 14: (19, 27), 15: (19, 27), 16: (19, 27),
        17: (19, 27), 18: (19, 27), 19: (19, 27), 20: (19, 27), 21: (19, 27),
        22: (18, 28), 23: (17, 29), 24: (16, 30), 25: (15, 31),
        26: (13, 33), 27: (12, 34), 28: (10, 36),
        29: (9, 37), 30: (9, 37), 31: (9, 37), 32: (9, 37), 33: (9, 37),
        34: (12, 34), 35: (16, 30), 36: (18, 28), 37: (18, 28), 38: (17, 29),
        39: (15, 31),
        40: (14, 32), 41: (14, 32), 42: (15, 31), 43: (17, 29), 44: (19, 27),
    }
    for y, (left, right) in spans.items():
        fill(y, left, right)

    # Separate the twin stabiliser blocks from the central single-engine body.
    for y in range(40, 45):
        cut(21, y)
        cut(25, y)

    # Canopy: leaf-shaped black cutout with a white fuselage rim.
    cut(23, 8)
    cut(23, 9)
    for y in (10, 11, 12):
        for x in (22, 23, 24):
            cut(x, y)
    cut(23, 13)

    img = Image.new("RGBA", (PLANE_SIZE, PLANE_SIZE), (0, 0, 0, 0))
    for y in range(PLANE_SIZE):
        for x in range(PLANE_SIZE):
            if px[y][x]:
                img.putpixel((x, y), (255, 255, 255, 255))
    return img


def build_exhaust_frame(half_widths):
    img = Image.new("RGBA", (EXHAUST_W, EXHAUST_H), (0, 0, 0, 0))
    for y, hw in enumerate(half_widths):
        if hw <= 0:
            continue
        for x in range(EXHAUST_CX - hw, EXHAUST_CX + hw + 1):
            img.putpixel((x, y), (255, 255, 255, 255))
    return img


def build_exhaust_sheet():
    frames = [build_exhaust_frame(hws) for hws in EXHAUST_STAGES]
    sheet = Image.new("RGBA", (EXHAUST_W * len(frames), EXHAUST_H), (0, 0, 0, 0))
    for i, frame in enumerate(frames):
        sheet.alpha_composite(frame, (i * EXHAUST_W, 0))
    return frames, sheet


def build_missile_states():
    """Return (boost, glide) 25x33 RGBA missile images, nose up."""
    px = [[0] * MISSILE_W for _ in range(MISSILE_H)]
    spans = {
        8: (12, 12),
        9: (11, 13), 10: (11, 13), 11: (11, 13), 12: (11, 13),
        13: (10, 14), 14: (10, 14),
        15: (11, 13), 16: (11, 13), 17: (11, 13), 18: (11, 13), 19: (11, 13),
        20: (10, 14), 21: (9, 15), 22: (9, 15), 23: (10, 14), 24: (11, 13),
    }
    for y, (left, right) in spans.items():
        for x in range(left, right + 1):
            px[y][x] = 1
    # Sensor/seam notch on the body and a recessed single-nozzle centre.
    px[14][12] = 0
    px[24][12] = 0

    glide = Image.new("RGBA", (MISSILE_W, MISSILE_H), (0, 0, 0, 0))
    for y in range(MISSILE_H):
        for x in range(MISSILE_W):
            if px[y][x]:
                glide.putpixel((x, y), WHITE)

    boost = glide.copy()
    # (row, half-width): one dark-red exhaust plume, no grey or orange.
    for y, half_width in [(25, 1), (26, 1), (27, 2), (28, 1), (29, 1), (30, 0)]:
        for x in range(MISSILE_CX - half_width, MISSILE_CX + half_width + 1):
            boost.putpixel((x, y), DARK_RED)
    return boost, glide


def scale_nearest(img, factor):
    return img.resize((img.width * factor, img.height * factor), Image.Resampling.NEAREST)


def main():
    fighter = build_fighter()
    frames, exhaust_sheet = build_exhaust_sheet()
    missile_boost, missile_glide = build_missile_states()

    (ROOT / "assets" / "sprites").mkdir(parents=True, exist_ok=True)
    (ROOT / "design").mkdir(parents=True, exist_ok=True)
    fighter.save(ROOT / "assets" / "sprites" / "player_f35.png")
    exhaust_sheet.save(ROOT / "assets" / "sprites" / "player_f35_exhaust.png")
    missile_boost.save(ROOT / "assets" / "sprites" / "missile_boost.png")
    missile_glide.save(ROOT / "assets" / "sprites" / "missile_glide.png")

    close = Image.new("RGBA", (63, 63), (0, 0, 0, 255))
    close.alpha_composite(fighter, (8, 8))
    scale_nearest(close, 8).convert("RGB").save(ROOT / "design" / "player_f35_closeup.png")

    # Five throttle-like art stages side by side for review, no labels.
    tile_w, tile_h = PLANE_SIZE, PLANE_SIZE + EXHAUST_H
    stages = Image.new("RGBA", (tile_w * len(frames), tile_h), (0, 0, 0, 255))
    for i, frame in enumerate(frames):
        x0 = i * tile_w
        stages.alpha_composite(fighter, (x0, 0))
        stages.alpha_composite(frame, (x0 + PLANE_CENTER - EXHAUST_CX, 45))
    scale_nearest(stages, 4).convert("RGB").save(ROOT / "design" / "player_f35_exhaust_stages.png")

    # Missile states side by side: boost on the left, glide on the right.
    gap = 3
    pair = Image.new("RGBA", (MISSILE_W * 2 + gap, MISSILE_H), (0, 0, 0, 0))
    pair.alpha_composite(missile_boost, (0, 0))
    pair.alpha_composite(missile_glide, (MISSILE_W + gap, 0))
    pair_bg = Image.new("RGBA", pair.size, (0, 0, 0, 255))
    pair_bg.alpha_composite(pair)
    scale_nearest(pair_bg, 12).convert("RGB").save(ROOT / "design" / "missile_states.png")

    # Fighter + missile at the same scale, for checking the size relationship.
    comparison = Image.new("RGBA", (100, 60), (0, 0, 0, 255))
    comparison.alpha_composite(fighter, (10, 6))
    comparison.alpha_composite(missile_boost, (65, 12))
    scale_nearest(comparison, 10).convert("RGB").save(ROOT / "design" / "missile_size_comparison.png")

    # Invariants: only the four-colour palette (plus transparency in sprites).
    plane_colors = {c for _, c in fighter.getcolors(maxcolors=PLANE_SIZE * PLANE_SIZE + 1)}
    assert plane_colors <= {(0, 0, 0, 0), (255, 255, 255, 255)}, plane_colors
    for frame in frames:
        cols = {c for _, c in frame.getcolors(maxcolors=EXHAUST_W * EXHAUST_H + 1)}
        assert cols <= {(0, 0, 0, 0), (255, 255, 255, 255)}, cols
    for img, name in [(missile_boost, "boost"), (missile_glide, "glide")]:
        cols = {c for _, c in img.getcolors(maxcolors=MISSILE_W * MISSILE_H + 1)}
        assert cols <= {(0, 0, 0, 0), (255, 255, 255, 255), DARK_RED}, (name, cols)
    print("Art built: fighter + exhaust frames + missile boost/glide states, four-colour palette only.")


if __name__ == "__main__":
    main()
