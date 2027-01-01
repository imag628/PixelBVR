"""Plot a 1500 km/h straight-flight speed-vs-time comparison for the two official missiles.

Physics source: official/missiles.json propulsion values, integrated at the
game's 60 Hz physics step with zero turn load:
    v <- max(0, v + (thrust - drag_coeff * v^2) * dt)
    thrust = boost_acceleration_kmh_s while age < power_seconds else 0
Starts at 1500 km/h; ends at the first 60 Hz sample with v <= 500 km/h
(the game's self-destruct threshold; both start above 500 so they must exceed it first).

Outputs:
    design/missile_speed_comparison_1500.png  (QQ-ready 1800x1280 chart)
    design/missile_speed_comparison_1500.csv
"""
from __future__ import annotations

import csv
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
DESIGN = ROOT / "design"
V0 = 1500.0
DT = 1.0 / 60.0


def simulate(entry: dict) -> tuple[list[tuple[float, float]], dict]:
    p = entry["propulsion"]
    power = float(p["power_seconds"])
    accel = float(p["boost_acceleration_kmh_s"])
    drag = float(p["drag_coeff"])
    limit = float(p["self_destruct_speed_kmh"])
    t = 0.0
    v = V0
    data = [(t, v)]
    peak = v
    t_peak = 0.0
    while t < 1000.0:
        thrust = accel if t < power - 1e-12 else 0.0
        v = max(0.0, v + (thrust - drag * v * v) * DT)
        t += DT
        data.append((round(t, 6), v))
        if v > peak:
            peak, t_peak = v, t
        if v <= limit:
            break
    return data, {
        "power": power, "accel": accel, "drag": drag, "limit": limit,
        "peak": peak, "t_peak": t_peak, "end": t,
    }


def main() -> None:
    entries = {m["id"]: m for m in json.loads((ROOT / "official" / "missiles.json").read_text(encoding="utf-8"))["missiles"]}
    aim_data, aim = simulate(entries["aim_120d"])
    r77_data, r77 = simulate(entries["r77_1"])
    with (DESIGN / "missile_speed_comparison_1500.csv").open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f)
        w.writerow(["time_s", "AIM-120D_kmh", "R-77-1_kmh"])
        aim_map = {t: v for t, v in aim_data}
        r77_map = {t: v for t, v in r77_data}
        for i in range(max(len(aim_data), len(r77_data))):
            t = aim_data[i][0] if i < len(aim_data) else r77_data[i][0]
            w.writerow([f"{t:.4f}", f"{aim_map.get(t, ''):.3f}" if t in aim_map else "", f"{r77_map.get(t, ''):.3f}" if t in r77_map else ""])

    # ---------- high-resolution (2x supersampled) drawing ----------
    S = 2
    W, H = 1800, 1280
    BG = (11, 17, 30)
    PANEL = (17, 26, 43)
    GRID = (36, 51, 76)
    AXIS = (117, 135, 163)
    TEXT = (231, 238, 249)
    MUTED = (151, 168, 193)
    AIM_COLOR = (77, 195, 255)
    R77_COLOR = (255, 159, 67)
    RED = (248, 113, 113)
    img = Image.new("RGBA", (W * S, H * S), BG + (255,))
    d = ImageDraw.Draw(img)
    FONT_DIR = Path("C:/Windows/Fonts")

    def font(name: str, size: int) -> ImageFont.FreeTypeFont:
        return ImageFont.truetype(str(FONT_DIR / name), size * S)

    f_title = font("msyhbd.ttc", 43)
    f_sub = font("msyh.ttc", 22)
    f_axis = font("msyh.ttc", 22)
    f_tick = font("arial.ttf", 20)
    f_tick_b = font("arialbd.ttf", 22)
    f_legend = font("msyhbd.ttc", 26)
    f_legend_sub = font("msyh.ttc", 19)
    f_box_head = font("msyhbd.ttc", 28)
    f_box = font("msyh.ttc", 21)
    f_big = font("arialbd.ttf", 31)
    f_note = font("msyh.ttc", 18)

    def p(x: float, y: float) -> tuple[int, int]:
        return (round(x * S), round(y * S))

    def txt(x: float, y: float, s: str, f: ImageFont.FreeTypeFont, fill, anchor="la"):
        d.text(p(x, y), s, font=f, fill=fill, anchor=anchor)

    # Chart geometry
    L, R, T, B = 160, 1700, 200, 850
    XMAX, YMIN, YMAX = 110.0, 0.0, 4500.0
    def X(t: float) -> float:
        return L + (t - 0.0) / (XMAX - 0.0) * (R - L)
    def Y(v: float) -> float:
        return B - (v - YMIN) / (YMAX - YMIN) * (B - T)

    # Header
    txt(60, 30, "AIM-120D  vs  R-77-1  ·  1500 km/h 直飞速度曲线", f_title, TEXT)
    txt(62, 96, "初始 1500 km/h · 无转向、过载为 0 · 按游戏 60 Hz 逐帧计算 · 降至 500 km/h 即自毁", f_sub, MUTED)

    # Plot background and grid
    d.rectangle([p(L, T), p(R, B)], fill=(9, 15, 26, 255), outline=AXIS, width=max(1, S))
    for v in range(0, 4501, 500):
        y = Y(v)
        d.line([p(L, y), p(R, y)], fill=GRID, width=max(1, S))
        txt(L - 16, y, f"{v}", f_tick_b if v in (1500, 4500) else f_tick, TEXT, "rm")
    for t in range(0, 111, 10):
        x = X(t)
        d.line([p(x, T), p(x, B)], fill=GRID, width=max(1, S))
        txt(x, B + 16, f"{t}", f_tick, TEXT, "ma")
    txt(L, T - 40, "速度 (km/h)", f_axis, MUTED, "la")
    txt((L + R) / 2, B + 58, "发射后时间 (秒)", f_axis, MUTED, "ma")

    # Highlight the 500 km/h self-destruct line and the 1500 km/h launch line.
    def dashed_h(y: float, color, dash=14, gap=10, width=2):
        x = L
        while x < R:
            d.line([p(x, y), p(min(x + dash, R), y)], fill=color, width=max(1, round(width * S)))
            x += dash + gap

    def dashed_v(x: float, color, dash=10, gap=8, width=2):
        y = T
        while y < B:
            d.line([p(x, y), p(x, min(y + dash, B))], fill=color, width=max(1, round(width * S)))
            y += dash + gap

    dashed_h(Y(500), RED + (180,), 12, 10, 2)
    dashed_h(Y(1500), (155, 173, 199), 6, 10, 1)
    txt(L + 16, Y(500) + 12, "500 km/h 自毁门限", f_note, RED, "la")
    txt(L + 12, Y(1500) - 12, "发射初速 1500 km/h", f_note, MUTED, "la")

    # Draw curves with soft glow on a separate RGBA overlay.
    overlay = Image.new("RGBA", img.size, (0, 0, 0, 0))
    od = ImageDraw.Draw(overlay)
    for data, color in ((aim_data, AIM_COLOR), (r77_data, R77_COLOR)):
        points = [p(X(t), Y(v)) for t, v in data]
        od.line(points, fill=color + (36,), width=round(14 * S), joint="curve")
        od.line(points, fill=color + (255,), width=round(4.5 * S), joint="curve")
    img = Image.alpha_composite(img, overlay)
    d = ImageDraw.Draw(img)

    # Peak and terminal markers.
    for st, data, color in ((aim, aim_data, AIM_COLOR), (r77, r77_data, R77_COLOR)):
        px, py = X(st["t_peak"]), Y(st["peak"])
        r = 7
        d.ellipse([p(px - r, py - r), p(px + r, py + r)], fill=color + (255,), outline=(255, 255, 255, 255), width=round(2 * S))
        ex, ey = X(data[-1][0]), Y(data[-1][1])
        r2 = 6
        d.ellipse([p(ex - r2, ey - r2), p(ex + r2, ey + r2)], fill=color + (255,), outline=(9, 15, 26, 255), width=round(1.5 * S))
    # Start point (both curves share it)
    d.ellipse([p(X(0) - 6, Y(1500) - 6), p(X(0) + 6, Y(1500) + 6)], fill=(240, 246, 255, 255), outline=(9, 15, 26, 255), width=round(1.5 * S))

    # Legend box (top-right, chart area is empty there after the early peaks)
    lx, ly, lw, lh = 1120, 215, 560, 166
    d.rounded_rectangle([p(lx, ly), p(lx + lw, ly + lh)], radius=round(14 * S), fill=PANEL + (235,), outline=(57, 77, 108, 255), width=round(1.5 * S))
    for i, (name, st, color) in enumerate((("AIM-120D", aim, AIM_COLOR), ("R-77-1", r77, R77_COLOR))):
        cy = ly + 38 + i * 79
        d.line([p(lx + 24, cy), p(lx + 72, cy)], fill=color, width=round(5 * S))
        d.ellipse([p(lx + 43, cy - 5), p(lx + 53, cy + 5)], fill=color + (255,))
        txt(lx + 88, cy - 20, name, f_legend, color if i == 0 else R77_COLOR)
        txt(lx + 24, cy + 15, f"峰值 {st['peak']:.0f} km/h @ {st['t_peak']:.1f}s  ·  500 km/h @ {st['end']:.1f}s", f_legend_sub, (205, 217, 234))

    # Summary parameter/result cards below the chart.
    cards = [
        (80, AIM_COLOR, "AIM-120D", aim, "6 s", "600 km/h/s", "1.8e-5"),
        (915, R77_COLOR, "R-77-1", r77, "5 s", "800 km/h/s", "2.4e-5"),
    ]
    for x0, color, name, st, power, accel, drag in cards:
        w = 805
        y0, h = 947, 184
        d.rounded_rectangle([p(x0, y0), p(x0 + w, y0 + h)], radius=round(14 * S), fill=PANEL + (255,), outline=(52, 70, 99, 255), width=round(1.5 * S))
        d.rectangle([p(x0 + 18, y0 + 20), p(x0 + 24, y0 + h - 20)], fill=color + (255,))
        txt(x0 + 40, y0 + 14, name, f_box_head, color)
        txt(x0 + w - 24, y0 + 16, f"峰值 {st['peak']:.0f} km/h @ {st['t_peak']:.1f}s", f_legend, TEXT, "ra")
        txt(x0 + 40, y0 + 62, f"动力 {power}  ·  加速 {accel}  ·  阻力系数 {drag}", f_box, (191, 205, 225))
        txt(x0 + 40, y0 + 97, f"500 km/h 自毁：{st['end']:.2f} s", f_legend, TEXT)
        # small speed at 10s, peak advantage, and launch
        v10 = next((v for t, v in (aim_data if name == "AIM-120D" else r77_data) if t >= 10.0 - 1e-9), None)
        txt(x0 + w - 24, y0 + 105, f"10.0s 时 {v10:.0f} km/h", f_box, (191, 205, 225), "ra")
        txt(x0 + 40, y0 + 140, f"从 {V0:.0f} km/h 起飞 → 峰值 {st['peak']:.0f} → 500 km/h 结束", f_note, MUTED)

    txt(60, 1170, "读图：R-77-1 在 0–5 s 加速更猛、峰值更高，但熄火更早且阻力更大；AIM-120D 多 1 s 动力，所以中后段速度更高、飞得更久。", f_box, TEXT)
    txt(60, 1212, "计算：dv/dt = 推力 − 阻力系数 × v²；直飞过载 0，因此转弯附加阻力为 0。数据源 official/missiles.json；完整逐帧数值见 design/missile_speed_comparison_1500.csv。", f_note, MUTED)

    final = img.convert("RGB").resize((W, H), Image.Resampling.LANCZOS)
    final.save(DESIGN / "missile_speed_comparison_1500.png")
    print("AIM-120D", {k: round(v, 3) for k, v in aim.items()})
    print("R-77-1", {k: round(v, 3) for k, v in r77.items()})
    print("saved", DESIGN / "missile_speed_comparison_1500.png", final.size)


if __name__ == "__main__":
    main()
