extends Control

## Red boundary-danger countdown at the top-center of the battle area.
## Shown only while the player is alive and inside the 4 km edge band.
## Position is intentionally 12% from the top, above G-load (25% from top)
## and STALL (one line above G-load), leaving all lower-center prompts clear.
## Text: "Back In 5s" .. "Back In 1s" in DARK_RED, jittering like STALL/G-load.

@export var player_path: NodePath
@export var pixel_scale: float = 8.0
@export_range(0.05, 0.20, 0.01) var vertical_fraction: float = 0.12
@export var jitter_interval_s: float = 0.035

const GLYPH_H := 5
const CELL_ADVANCE := 6.0
const GLYPHS := {
	"B": ["11110", "10001", "11110", "10001", "11110"],
	"a": ["01110", "00001", "01111", "10001", "01111"],
	"c": ["01110", "10001", "10000", "10001", "01110"],
	"k": ["10001", "10010", "11100", "10010", "10001"],
	"I": ["01110", "00100", "00100", "00100", "01110"],
	"n": ["10110", "11001", "10001", "10001", "10001"],
	"s": ["01111", "10000", "01110", "00001", "11110"],
	"1": ["00100", "01100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00010", "00100", "11111"],
	"3": ["11110", "00001", "01110", "00001", "11110"],
	"4": ["10010", "10010", "11111", "00010", "00010"],
	"5": ["11111", "10000", "11110", "00001", "11110"],
	" ": [],
}
const JITTER_OFFSETS := [
	Vector2(2, -1), Vector2(-2, 1), Vector2(-1, -2), Vector2(1, 2),
	Vector2(2, 1), Vector2(-2, -1), Vector2(1, -2), Vector2(0, 2),
	Vector2(-1, 1), Vector2(2, 2), Vector2(-2, -1), Vector2(1, 1),
]

var _player: Node
var _shake_time: float = 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path)
	if _player == null:
		push_warning("BoundaryWarningHud: player node not found")
	queue_redraw()


func _is_warning_active() -> bool:
	if _player == null:
		return false
	return bool(_player.get("alive")) and bool(_player.get("in_boundary_zone"))


func get_display_text() -> String:
	if not _is_warning_active():
		return ""
	var remaining := maxf(float(_player.get("boundary_time_remaining")), 0.001)
	var seconds := clampi(ceili(remaining), 1, 5)
	return "Back In %ds" % seconds


func _process(delta: float) -> void:
	if _is_warning_active():
		_shake_time += delta
	else:
		_shake_time = 0.0
	queue_redraw()


func _draw() -> void:
	var text := get_display_text()
	if text.is_empty():
		return
	var glyph_height := GLYPH_H * pixel_scale
	var text_width := ((text.length() * CELL_ADVANCE) - 1.0) * pixel_scale
	# Top-center of the battle area, safely above G-load/STALL and all lower
	# center prompts (distance, Target Destroyed, weapon switch notice).
	var center := Vector2(size.x * 0.5, size.y * vertical_fraction)
	var shake: Vector2 = JITTER_OFFSETS[int(_shake_time / jitter_interval_s) % JITTER_OFFSETS.size()]
	var origin: Vector2 = center - Vector2(text_width * 0.5, glyph_height * 0.5) + shake
	_draw_text(text, origin, GamePalette.DARK_RED)


func _draw_text(text: String, origin: Vector2, color: Color) -> void:
	# The warning sits over the dark-red boundary hatch, so give every glyph
	# pixel a black outline first. The letters themselves stay DARK_RED.
	var outline: float = maxf(pixel_scale * 0.75, 2.0)
	for pass_index in range(2):
		var cursor_x := origin.x
		for i in range(text.length()):
			var glyph: Array = GLYPHS.get(text[i], [])
			for row in range(glyph.size()):
				var bits: String = glyph[row]
				for col in range(bits.length()):
					if bits[col] != "1":
						continue
					var cell := Rect2(cursor_x + col * pixel_scale, origin.y + row * pixel_scale, pixel_scale, pixel_scale)
					if pass_index == 0:
						draw_rect(cell.grow(outline), GamePalette.BLACK)
					else:
						draw_rect(cell, color)
			cursor_x += CELL_ADVANCE * pixel_scale
