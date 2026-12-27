extends Control

## Battle-area notification shown when the enemy aircraft is destroyed.
## "Target Destroyed" sits one pixel-font row below the LockHud distance readout,
## centered horizontally. It starts opaque white and fades linearly over 4 s.
## It is independent of radar lock state and is not part of UiShake.

@export var pixel_scale: float = 7.0
@export var distance_vertical_fraction: float = 0.75
@export var fade_seconds: float = 4.0
@export var notice_text: String = "Target Destroyed"

const GLYPH_W := 5
const GLYPH_H := 5
const CELL_ADVANCE := 6.0

## Mixed-case pixel glyphs for "Target Destroyed"; the uppercase T/D reuse the
## existing 5x5 shapes. Lowercase g/y use one extra descender row.
const GLYPHS := {
	"T": ["11111", "00100", "00100", "00100", "00100"],
	"D": ["11110", "10001", "10001", "10001", "11110"],
	"a": ["01110", "00001", "01111", "10001", "01111"],
	"r": ["10110", "11001", "10000", "10000", "10000"],
	"g": ["01111", "10001", "10001", "01111", "00001", "01110"],
	"e": ["01110", "10001", "11111", "10000", "01110"],
	"t": ["01000", "11110", "01000", "01000", "00111"],
	"s": ["01111", "10000", "01110", "00001", "11110"],
	"o": ["01110", "10001", "10001", "10001", "01110"],
	"y": ["10001", "10001", "10001", "01111", "00001", "01110"],
	"d": ["00001", "01111", "10001", "10001", "01111"],
	" ": [],
}

var _elapsed: float = 0.0
var _active: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)


func show_notice() -> void:
	_elapsed = 0.0
	_active = true
	visible = true
	set_process(true)
	queue_redraw()


func get_fade_alpha() -> float:
	if not _active:
		return 0.0
	return clampf(1.0 - _elapsed / maxf(fade_seconds, 0.0001), 0.0, 1.0)


func _process(delta: float) -> void:
	if not _active:
		return
	_elapsed += delta
	if _elapsed >= fade_seconds:
		_elapsed = fade_seconds
		_active = false
		visible = false
		set_process(false)
	queue_redraw()


func _draw() -> void:
	if not _active:
		return
	var alpha := get_fade_alpha()
	if alpha <= 0.0:
		return
	var color := Color(1.0, 1.0, 1.0, alpha)
	var glyph_height := UiFont.pixel_height(pixel_scale)
	var text_width := UiFont.text_width(notice_text, pixel_scale)
	# Same centered anchor as LockHud's distance line, then one text row plus a
	# small gap lower (Fusion ink height 35 px + 7 px gap at pixel_scale 7).
	var distance_top := size.y * distance_vertical_fraction - glyph_height * 0.5
	var origin := Vector2(
		size.x * 0.5 - text_width * 0.5,
		distance_top + UiFont.pixel_height(pixel_scale) + 7.0
	)
	_draw_text(notice_text, origin, color)


func _draw_text(text: String, origin: Vector2, color: Color) -> void:
	UiFont.draw_top_left(self, text, origin, pixel_scale, color)
