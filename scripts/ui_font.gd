extends Node

## Global UI typography: Fusion Pixel Font (SIL OFL 1.1).
##
## Latin/digits use the 8px proportional SC font (A); Chinese glyphs fall back
## to the 10px proportional SC font (B). Both are rendered as crisp pixel glyphs
## (no antialiasing / hinting / subpixel positioning / mipmaps).
##
## Legacy UI code expressed sizes as "pixel_scale" for a 5x5 bitmap font.
## Fusion A is narrower/lighter than that old font at the same cap height, so
## sizes are calibrated upward: font_size = round(pixel_scale * 8). For A's
## 8px native grid this is always an integer scale (pixel_scale 5 -> 40 = 8*5),
## restoring the visual weight/width the menus had before the font switch.
## Use pixel_size()/text_width()/draw_top_left()/draw_centered() from custom
## _draw code instead of hard-coded 6*scale cell widths.

const A_LATIN := "res://assets/fonts/fusion/fusion-pixel-8px-proportional-sc-latin.woff2"
const A_EXTRA := "res://assets/fonts/fusion/fusion-pixel-8px-proportional-sc-extra.woff2"
const B_LATIN := "res://assets/fonts/fusion/fusion-pixel-10px-proportional-sc-latin.woff2"
const B_EXTRA := "res://assets/fonts/fusion/fusion-pixel-10px-proportional-sc-extra.woff2"

var _font: FontFile


func _ready() -> void:
	_ensure_font()
	# Make any plain Control / ThemeDB.fallback_font user (debug text, future
	# labels) inherit the same A+B typography automatically.
	ThemeDB.fallback_font = _font


func _ensure_font() -> void:
	if _font != null:
		return
	var a_latin := load(A_LATIN) as FontFile
	var a_extra := load(A_EXTRA) as FontFile
	var b_latin := load(B_LATIN) as FontFile
	var b_extra := load(B_EXTRA) as FontFile
	if a_latin == null or a_extra == null or b_latin == null or b_extra == null:
		push_error("UiFont: failed to load Fusion Pixel font files")
		return
	for face in [a_latin, b_extra, b_latin, a_extra]:
		face.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		face.hinting = TextServer.HINTING_NONE
		face.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		face.generate_mipmaps = false
		face.allow_system_fallback = false
	# A Latin/digits first. Chinese comes from B (10px) before any remaining
	# A-extra glyphs; B Latin covers punctuation absent from A Latin.
	a_latin.fallbacks = [b_extra, b_latin, a_extra]
	_font = a_latin


func font() -> FontFile:
	_ensure_font()
	return _font


func pixel_size(pixel_scale: float) -> int:
	return maxi(1, int(round(pixel_scale * 8.0)))


func pixel_height(pixel_scale: float) -> float:
	# Fusion A's cap/ink height is 0.75 of the requested font size (descenders
	# can extend a little further). Centering/row calculations use this so the
	# visible glyphs, not the font's padded em box, sit centered in the old boxes.
	return float(pixel_size(pixel_scale)) * 0.75


func text_width(text: String, pixel_scale: float) -> float:
	var f := font()
	if f == null or text.is_empty():
		return 0.0
	var display := Loc.tr_display(text)
	return f.get_string_size(display, HORIZONTAL_ALIGNMENT_LEFT, -1, pixel_size(pixel_scale)).x


## Legacy-compatible draw helper: `origin` is the top-left of the old 5x5
## glyph cell; Fusion's cap top is placed at that same top edge.
func draw_top_left(canvas: CanvasItem, text: String, origin: Vector2, pixel_scale: float, color: Color) -> void:
	var f := font()
	if f == null or text.is_empty():
		return
	var font_size := pixel_size(pixel_scale)
	var display := Loc.tr_display(text)
	canvas.draw_string(f, Vector2(origin.x, origin.y + float(font_size) * 0.75), display, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func draw_centered(canvas: CanvasItem, text: String, center: Vector2, pixel_scale: float, color: Color) -> void:
	var f := font()
	if f == null or text.is_empty():
		return
	var font_size := pixel_size(pixel_scale)
	var display := Loc.tr_display(text)
	var width := f.get_string_size(display, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	canvas.draw_string(f, Vector2(center.x - width * 0.5, center.y + float(font_size) * 0.375), display, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
