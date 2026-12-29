#!/usr/bin/env python3
"""Build the printable A4 PixelBVR bilingual glossary / JSON reference sheet.

Reads the live localization/ui.json and official aircraft/missiles JSON so the
printed reference never drifts from the current data. Outputs:
  design/PixelBVR_A4_Reference_2026-12-28.docx
  design/PixelBVR_A4_Reference_2026-12-28_full_glossary.csv
The .docx is converted to the print PDF with LibreOffice (document_convert).
"""

from __future__ import annotations

import csv
import json
from pathlib import Path

from docx import Document
from docx.enum.table import WD_ALIGN_VERTICAL, WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_TAB_ALIGNMENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Mm, Pt, RGBColor


ROOT = Path(__file__).resolve().parent.parent
OUT_BASE = "PixelBVR_A4_Reference_2026-12-28"
LATIN = "Segoe UI"
MONO = "Consolas"
CJK = "Microsoft YaHei"
INK = "111827"
MUTED = "4B5563"
RULE = "BFC6D0"
BAND = "E3E7ED"
FRONT_SIZE = 6.9
FRONT_LINE = 7.55


# The printable side is a curated term-level glossary that fits readably on one
# A4 side. The companion CSV carries all 304 entries (long templates, errors,
# every Config description, ...).
GLOSSARY_GROUPS = [
    ("A  主菜单 / Main menu", [
        "QUICKSTART", "SOLO", "LAN", "AIRCRAFTS", "DEBUG", "SETTINGS", "EXIT",
        "BACK", "START", "SELECT", "CONFIRM", "DELETE", "COPY", "COPY AS CUSTOM",
        "APPLY", "CURRENT", "OFFICIAL", "CUSTOM", "DEBUG MODE ON", "NO ENTRIES",
    ]),
    ("B  模式·机型·页面 / Modes & pages", [
        "AI VS AI", "AI CONTROLS BOTH SIDES", "LEFT AI", "RIGHT AI", "DIFFICULTY",
        "ARCADE", "REALISTIC", "FULLSIM", "EXPOWER", "PLAYER AIRCRAFT", "AI AIRCRAFT",
        "AI DIFFICULTY", "OFFICIAL AIRCRAFT", "CUSTOM AIRCRAFT", "NOT AVAILABLE IN LAN",
        "PVP KEY BINDINGS", "CLASSIC PVP",
    ]),
    ("C  设置与改键 / Settings & keys", [
        "MASTER VOLUME", "LANGUAGE", "DISPLAY MODE", "FULLSCREEN", "WINDOWED",
        "TOUCH MODE", "ON", "OFF", "KEY BINDINGS", "RESET DEFAULTS", "PRESS A KEY",
        "IN USE", "RESERVED", "THROTTLE UP", "THROTTLE DOWN", "STEER LEFT", "STEER RIGHT",
        "FIRE", "SWITCH WEAPON", "CHAFF", "RELOAD", "SWITCH",
    ]),
    ("D1  HUD·读数 / HUD readouts", [
        "SPD %s KM/H", "THR  %s", "AB", "GUN", "MSL", "GUN  %3d",
        "MSL  %d/%d", "CHF   %d", "Target Destroyed", "STALL : %ds",
        "Back In %ds", "ENEMY MSL", "MARGIN %s",
    ]),
    ("D2  状态与告警 / States & warnings", [
        "NONE", "DATALINK", "STRAIGHT", "INS-SRCH", "ACTIVE", "NO LOCK", "HIT", "ENDED",
        "SEARCH", "MISSILE_ATTACK", "MISSILE_DEFENSE", "DOGFIGHT", "three_nine",
        "escape", "YES", "NO", "UNKNOWN",
    ]),
    ("E  暂停·胜负 / Pause & results", [
        "RESUME", "REMATCH", "MAIN MENU", "CHANGE AIRCRAFT", "PAUSED", "SPLASHED",
        "MISSION", "ACCOMPLISHED", "PLAYER %d WINS",
    ]),
    ("F  LAN·PVP / Network & local duel", [
        "HOST A LOBBY", "JOIN A HOST", "JOIN LOBBY", "SHARE IP + PORT",
        "ENTER HOST IP + PORT", "HOST IP", "PORT", "YOUR NAME", "HOST", "CLIENT",
        "READY", "NOT READY", "LEAVE", "WAITING FOR HOST RESPONSE...",
        "WAITING FOR HOST TO START", "CONNECTED — OFFICIAL CONFIG VERIFIED",
        "LOBBY IS FULL", "ENTER THE HOST IP", "ENTER A PORT BETWEEN 1 AND 65535",
        "CANNOT START HOST", "CANNOT JOIN HOST", "CLIENT DISCONNECTED",
        "HOST DISCONNECTED", "PLAYER 1 AIRCRAFT", "PLAYER 2 AIRCRAFT",
    ]),
    ("G  配置与错误 / Config & errors", [
        "OFFICIAL PRESET - READ ONLY",
        "OFFICIAL PRESET IS READ ONLY - COPY AS CUSTOM TO EDIT",
        "EDITING - ENTER TO CONFIRM", "UNSAVED CHANGES - CLICK APPLY", "APPLIED",
        "NO CHANGES", "COPY FAILED", "APPLY FAILED", "INVALID INPUT",
        "CUSTOM COPY CREATED - EDIT AND APPLY", "REQUIRED", "UNKNOWN MISSILE ID",
        "TRUE OR FALSE", "INTEGER REQUIRED", "NUMBER REQUIRED", "MUST BE >= %s",
        "OFFICIAL PRESET CANNOT BE DELETED", "CONFIG FILE UNREADABLE",
        "CANNOT WRITE CONFIG", "REJECTED BY CONFIG LOADER - RESTORED", "DELETED",
    ]),
]

# Keep the two physical columns balanced (rows include one category band per group).
SIDE_SPLIT_INDEX = 4  # left: A, B, C, D1; right: D2, E, F, G


def set_run(run, text, *, size=7.0, bold=False, color=INK, latin=LATIN, mono=False):
    run.text = text
    run.font.name = MONO if mono else latin
    run.font.size = Pt(size)
    run.font.bold = bold
    run.font.color.rgb = RGBColor.from_string(color)
    rpr = run._element.get_or_add_rPr()
    rfonts = rpr.find(qn("w:rFonts"))
    if rfonts is None:
        rfonts = OxmlElement("w:rFonts")
        rpr.append(rfonts)
    latin_name = MONO if mono else latin
    rfonts.set(qn("w:ascii"), latin_name)
    rfonts.set(qn("w:hAnsi"), latin_name)
    rfonts.set(qn("w:cs"), latin_name)
    rfonts.set(qn("w:eastAsia"), CJK)
    return run


def para(container, *, before=0.0, after=0.0, line_pt=None, keep_next=False):
    p = container.add_paragraph()
    pf = p.paragraph_format
    pf.space_before = Pt(before)
    pf.space_after = Pt(after)
    pf.widow_control = False
    if line_pt is not None:
        pf.line_spacing = Pt(line_pt)
    if keep_next:
        pf.keep_with_next = True
    return p


def add_bottom_border(p, color=RULE, sz=6, space=2):
    ppr = p._p.get_or_add_pPr()
    pbdr = OxmlElement("w:pBdr")
    bottom = OxmlElement("w:bottom")
    bottom.set(qn("w:val"), "single")
    bottom.set(qn("w:sz"), str(sz))
    bottom.set(qn("w:space"), str(space))
    bottom.set(qn("w:color"), color)
    pbdr.append(bottom)
    ppr.append(pbdr)


def set_cell_margin(table, top=6, start=34, bottom=6, end=34):
    tblpr = table._tbl.tblPr
    mar = OxmlElement("w:tblCellMar")
    for key, value in (("top", top), ("start", start), ("bottom", bottom), ("end", end)):
        node = OxmlElement(f"w:{key}")
        node.set(qn("w:w"), str(value))
        node.set(qn("w:type"), "dxa")
        mar.append(node)
    tblpr.append(mar)


def set_table_borders(table, *, color=RULE, inside_color="D8DCE2", outer_sz=4, inside_sz=3):
    tblpr = table._tbl.tblPr
    borders = OxmlElement("w:tblBorders")
    for edge in ("top", "left", "bottom", "right", "insideH", "insideV"):
        b = OxmlElement(f"w:{edge}")
        b.set(qn("w:val"), "single")
        b.set(qn("w:sz"), str(outer_sz if edge in ("top", "left", "bottom", "right") else inside_sz))
        b.set(qn("w:space"), "0")
        b.set(qn("w:color"), color if edge in ("top", "left", "bottom", "right") else inside_color)
        borders.append(b)
    tblpr.append(borders)


def set_col_widths(table, widths_mm):
    table.autofit = False
    tblpr = table._tbl.tblPr
    layout = OxmlElement("w:tblLayout")
    layout.set(qn("w:type"), "fixed")
    tblpr.append(layout)
    tblw = OxmlElement("w:tblW")
    tblw.set(qn("w:w"), str(sum(int(Mm(w).twips) for w in widths_mm)))
    tblw.set(qn("w:type"), "dxa")
    tblpr.append(tblw)
    grid = table._tbl.tblGrid
    for i, col in enumerate(grid.gridCol_lst):
        col.set(qn("w:w"), str(int(Mm(widths_mm[i]).twips)))
    for row in table.rows:
        for i, cell in enumerate(row.cells):
            cell.width = Mm(widths_mm[i])


def shade(cell, fill):
    tcpr = cell._tc.get_or_add_tcPr()
    old = tcpr.find(qn("w:shd"))
    if old is not None:
        tcpr.remove(old)
    shd = OxmlElement("w:shd")
    shd.set(qn("w:fill"), fill)
    shd.set(qn("w:val"), "clear")
    tcpr.append(shd)


def no_split(row):
    trpr = row._tr.get_or_add_trPr()
    trpr.append(OxmlElement("w:cantSplit"))


def fill_cell(cell, text, *, bold=False, color=INK, size=FRONT_SIZE, band=False, mono=False):
    p = cell.paragraphs[0]
    pf = p.paragraph_format
    pf.space_before = Pt(0)
    pf.space_after = Pt(0)
    pf.line_spacing = Pt(FRONT_LINE)
    pf.keep_with_next = False
    cell.vertical_alignment = WD_ALIGN_VERTICAL.CENTER
    for child in list(p._p):
        if child.tag == qn("w:r"):
            p._p.remove(child)
    if text:
        set_run(p.add_run(), text, size=size, bold=bold, color=color, mono=mono)
    if band:
        shade(cell, BAND)


def add_page_field(paragraph):
    run = paragraph.add_run()
    set_run(run, "", size=6.4, color=MUTED)
    fld_begin = OxmlElement("w:fldChar")
    fld_begin.set(qn("w:fldCharType"), "begin")
    instr = OxmlElement("w:instrText")
    instr.set(qn("xml:space"), "preserve")
    instr.text = " PAGE "
    fld_end = OxmlElement("w:fldChar")
    fld_end.set(qn("w:fldCharType"), "end")
    run._r.append(fld_begin)
    run._r.append(instr)
    run._r.append(fld_end)


def make_header_footer(doc):
    section = doc.sections[0]
    footer = section.footer
    fp = footer.paragraphs[0]
    fp.alignment = WD_ALIGN_PARAGRAPH.CENTER
    fp.paragraph_format.space_before = Pt(0)
    fp.paragraph_format.space_after = Pt(0)
    set_run(fp.add_run(), "PixelBVR · A4 双面参考 · 2026-12-28 · 打印：A4 纵向 / 实际大小 100% / 双面长边翻转 · 第 ", size=6.4, color=MUTED)
    add_page_field(fp)
    set_run(fp.add_run(), " 页 / 2", size=6.4, color=MUTED)


def title_block(doc, title, side_label, subtitle):
    p = doc.add_paragraph()
    p.paragraph_format.space_before = Pt(0)
    p.paragraph_format.space_after = Pt(1.5)
    p.paragraph_format.tab_stops.add_tab_stop(Mm(192), WD_TAB_ALIGNMENT.RIGHT)
    set_run(p.add_run(), title, size=15.0, bold=True)
    set_run(p.add_run(), "\t" + side_label, size=8.0, bold=True, color=MUTED)
    sp = doc.add_paragraph()
    sp.paragraph_format.space_before = Pt(0)
    sp.paragraph_format.space_after = Pt(3.6)
    set_run(sp.add_run(), subtitle, size=6.9, color=MUTED)
    add_bottom_border(sp)


def build_glossary_sequences(zh):
    sequences = []
    for start, end in ((0, SIDE_SPLIT_INDEX), (SIDE_SPLIT_INDEX, len(GLOSSARY_GROUPS))):
        seq = []
        for title, keys in GLOSSARY_GROUPS[start:end]:
            seq.append(("cat", title))
            for key in keys:
                if key not in zh:
                    raise KeyError(f"missing Chinese glossary key: {key!r}")
                seq.append(("entry", key.rstrip(), zh[key].rstrip()))
        sequences.append(seq)
    return sequences


def build_front(doc, zh):
    printed_count = sum(len(keys) for _, keys in GLOSSARY_GROUPS)
    total_count = len(zh) + len(json.loads((ROOT / "localization/ui.json").read_text(encoding="utf-8"))["en"])
    title_block(
        doc,
        "PixelBVR 中英双语词表 · 审校印刷版",
        "正面 / FRONT",
        f"2026-12-28 · 高频核心词条 {printed_count} 条（双栏、英文｜中文并排）· 完整 {total_count} 条见随附 CSV / localization/ui.json · 可编辑 DOCX 可直接改中文/英文译文",
    )

    seq_a, seq_b = build_glossary_sequences(zh)
    rows = max(len(seq_a), len(seq_b))
    widths = [46.0, 44.0, 46.0, 44.0]
    table = doc.add_table(rows=rows + 1, cols=4)
    table.alignment = WD_TABLE_ALIGNMENT.CENTER
    set_table_borders(table)
    set_col_widths(table, widths)
    set_cell_margin(table)

    # Header row.
    header = table.rows[0]
    for i, text in enumerate(("English  (key / source)", "中文（译文）", "English  (key / source)", "中文（译文）")):
        fill_cell(header.cells[i], text, bold=True, size=FRONT_SIZE, band=True)
    no_split(header)

    for row_index in range(rows):
        row = table.rows[row_index + 1]
        no_split(row)
        for side, seq in ((0, seq_a), (1, seq_b)):
            base = side * 2
            if row_index >= len(seq):
                fill_cell(row.cells[base], "")
                fill_cell(row.cells[base + 1], "")
                continue
            item = seq[row_index]
            if item[0] == "cat":
                fill_cell(row.cells[base], item[1], bold=True, size=FRONT_SIZE, color="1F2937", band=True)
                fill_cell(row.cells[base + 1], "", band=True)
            else:
                fill_cell(row.cells[base], item[1], size=FRONT_SIZE)
                fill_cell(row.cells[base + 1], item[2], size=FRONT_SIZE)

    p = para(doc, before=3.0, after=0.0, line_pt=8.6)
    set_run(p.add_run(), "审校：", size=6.6, bold=True)
    set_run(p.add_run(), "PDF 可直接打印标注；DOCX 可直接改译文后另存/导出。占位符（%s、%d）与空格宽度属于程序模板，修改时请保留。", size=6.6, color=MUTED)
    p = para(doc, before=1.0, after=0.0, line_pt=8.6)
    set_run(p.add_run(), "完整词表：", size=6.6, bold=True)
    set_run(p.add_run(), "随附 " + OUT_BASE + "_full_glossary.csv（UTF-8 BOM，Excel 可直接打开）含 ui.json 全部 " + str(total_count) + " 条：编号、方向、正面分组与空白“校订”列，包含 Config 的 57 条字段说明与全部长句/错误提示。", size=6.6, color=MUTED)
    p = para(doc, before=1.0, after=0.0, line_pt=8.6)
    set_run(p.add_run(), "保留不译：", size=6.6, bold=True)
    set_run(p.add_run(), "PIXELBVR、PVP、1V1、AI、型号名（F-35A / AIM-120D 等）、键帽名（Space / Esc / W）、单位（KM/H、G、%）以及用户自填内容。", size=6.6, color=MUTED)


def build_back(doc):
    aircraft = json.loads((ROOT / "official/aircraft.json").read_text(encoding="utf-8-sig"))
    missiles = json.loads((ROOT / "official/missiles.json").read_text(encoding="utf-8-sig"))
    title_block(
        doc,
        "PixelBVR 当前 JSON 全项目参考 · F-35A / AIM-120D",
        "反面 / BACK",
        "来源：official/aircraft.json 与 official/missiles.json（原样格式化）· F-35A 条目 32 个叶字段 · AIM-120D 条目 27 个叶字段 · 2026-12-28",
    )

    table = doc.add_table(rows=1, cols=2)
    table.alignment = WD_TABLE_ALIGNMENT.CENTER
    set_table_borders(table, color=RULE, inside_color=RULE, outer_sz=4, inside_sz=4)
    set_col_widths(table, [96.0, 96.0])
    set_cell_margin(table, top=24, start=30, bottom=24, end=30)
    no_split(table.rows[0])

    panels = [
        (
            "飞机 · F-35A   (id: f35a_current)",
            "official/aircraft.json · 顶层 schema_version=1 · 数组 aircraft · 32 个叶字段",
            json.dumps(aircraft, ensure_ascii=False, indent=2),
        ),
        (
            "导弹 · AIM-120D   (id: aim_120d)",
            "official/missiles.json · 顶层 schema_version=1 · 数组 missiles · 27 个叶字段",
            json.dumps(missiles, ensure_ascii=False, indent=2),
        ),
    ]
    for cell, (heading, meta, text) in zip(table.rows[0].cells, panels):
        p = cell.paragraphs[0]
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(1.0)
        set_run(p.add_run(), heading, size=9.0, bold=True, color="1F2937")
        pm = cell.add_paragraph()
        pm.paragraph_format.space_before = Pt(0)
        pm.paragraph_format.space_after = Pt(3.0)
        set_run(pm.add_run(), meta, size=6.6, color=MUTED)
        add_bottom_border(pm, color="D8DCE2", sz=4, space=2)
        for line in text.splitlines():
            jp = cell.add_paragraph()
            jp.paragraph_format.space_before = Pt(0)
            jp.paragraph_format.space_after = Pt(0)
            jp.paragraph_format.line_spacing = Pt(8.35)
            jp.paragraph_format.widow_control = False
            set_run(jp.add_run(), line if line else " ", size=7.15, mono=True, color="0F172A")

    p = para(doc, before=5.2, after=1.5)
    set_run(p.add_run(), "设计速记 / Notes for new aircraft & missiles", size=8.2, bold=True, color="1F2937")

    notes = [
        ("顶层与增改：", "两个文件顶层为 schema_version = 1 与数组（aircraft / missiles）；每个对象必须保留完整的叶字段。游戏内走 AIRCRAFTS → CONFIG → COPY AS CUSTOM 自动生成自定义副本；或复制 config/ 下的用户副本编辑。新 id 必须唯一；飞机的 loadout.missile_id 必须指向已存在的导弹 id。"),
        ("单位：", "_kmh = km/h；_kmh_s = km/h/s；_km = km；_deg = 度；_seconds = 秒；_per_s / _per_second = 每秒；_rate = 发射密度；drag / ratio / mass_increase 等为无量纲；布尔值写 true / false。"),
        ("参考值：", "F-35A / AIM-120D 是当前官方预设的完整数值，仅作模板与量级参考；不要把它当作所有机型的固定数值。不同 aircraft 的贴图、飞行与雷达参数、导弹 ID 可各自不同；自定义配置优先写入 config/，不要改官方预设。"),
        ("打印：", "本页数据取自提交时的 official/*.json；若之后更新了官方配置，请重新运行 tools/build_reference_sheet.py 生成新版。正反页内容各自独立，双面打印建议“沿长边翻转”。"),
    ]
    for head, body in notes:
        np = para(doc, before=1.0, after=0.0, line_pt=9.1)
        set_run(np.add_run(), "• " + head, size=7.0, bold=True, color="1F2937")
        set_run(np.add_run(), body, size=7.0, color="263244")


def build_docx(zh):
    doc = Document()
    sec = doc.sections[0]
    sec.page_width = Mm(210)
    sec.page_height = Mm(297)
    sec.left_margin = Mm(9)
    sec.right_margin = Mm(9)
    sec.top_margin = Mm(8)
    sec.bottom_margin = Mm(11)
    sec.footer_distance = Mm(4.0)
    normal = doc.styles["Normal"]
    normal.font.name = LATIN
    normal.font.size = Pt(7.0)
    normal.paragraph_format.space_after = Pt(0)
    normal.paragraph_format.space_before = Pt(0)
    rpr = normal.element.get_or_add_rPr()
    rfonts = rpr.find(qn("w:rFonts"))
    if rfonts is None:
        rfonts = OxmlElement("w:rFonts")
        rpr.append(rfonts)
    rfonts.set(qn("w:eastAsia"), CJK)
    make_header_footer(doc)
    build_front(doc, zh)
    # Hard page break between the front and back sides.
    br = doc.add_paragraph()
    br.paragraph_format.space_before = Pt(0)
    br.paragraph_format.space_after = Pt(0)
    run = br.add_run()
    run.add_break()
    from docx.enum.text import WD_BREAK
    run.add_break(WD_BREAK.PAGE)
    build_back(doc)
    out = ROOT / "design" / f"{OUT_BASE}.docx"
    doc.save(out)
    return out


def build_csv(zh, en):
    # Group lookup for front-printed entries.
    front_group = {}
    for title, keys in GLOSSARY_GROUPS:
        for key in keys:
            front_group[key] = title
    rows = []
    idx = 0
    for key, value in zh.items():
        idx += 1
        rows.append([
            idx, "英文 → 中文", str(key).replace("\n", "\\n"), str(value).replace("\n", "\\n"),
            front_group.get(key, ""),
            "localization/ui.json · zh_CN",
            "",
        ])
    for key, value in en.items():
        idx += 1
        if key in ("超级大肥电", "老美常用的120D，不是区啊"):
            group = "H 官方说明 / Official flavor"
        elif key in ("本机", "敌机", "全图"):
            group = "I Debug 标签 / Debug labels"
        else:
            group = "J Config 字段说明 / Config metadata"
        rows.append([
            idx, "中文 → 英文", str(value).replace("\n", "\\n"), str(key).replace("\n", "\\n"),
            group,
            "localization/ui.json · en",
            "",
        ])
    out = ROOT / "design" / f"{OUT_BASE}_full_glossary.csv"
    with out.open("w", encoding="utf-8-sig", newline="") as fh:
        writer = csv.writer(fh)
        writer.writerow(["编号 No.", "方向 Direction", "English", "中文", "正面分组 Printed group", "来源 Source", "校订 Revision notes"])
        writer.writerows(rows)
    return out, len(rows)


def main():
    data = json.loads((ROOT / "localization/ui.json").read_text(encoding="utf-8"))
    zh, en = data["zh_CN"], data["en"]
    for side in build_glossary_sequences(zh):
        print("glossary rows incl. category:", len(side))
    docx_path = build_docx(zh)
    csv_path, count = build_csv(zh, en)
    print("DOCX", docx_path, docx_path.stat().st_size)
    print("CSV", csv_path, count, csv_path.stat().st_size)


if __name__ == "__main__":
    main()
