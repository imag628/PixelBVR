extends Control

## Screen-space G-load HUD. It shows the current lateral load only at >= 6 G,
## in white, and deliberately jitters the text while it is visible. The font
## is fixed in screen pixels and is independent of camera zoom.
##
## Position: horizontally centred in the battle area, about three quarters of
## the way up from its bottom edge (i.e. one quarter of its height from top).

@export var player_path: NodePath
@export var pixel_scale: float = 8.0
@export var visible_threshold_g: float = 6.0
@export var jitter_interval_s: float = 0.035

var _player: Node
var _shake_time: float = 0.0

const GLYPH_W := 5
const GLYPH_H := 5
const CELL_ADVANCE := 6.0

const GLYPHS := {
	"0": ["01110", "10001", "10001", "10001", "01110"],
	"1": ["00100", "01100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00010", "00100", "11111"],
	"3": ["11110", "00001", "01110", "00001", "11110"],
	"4": ["10010", "10010", "11111", "00010", "00010"],
	"5": ["11111", "10000", "11110", "00001", "11110"],
	"6": ["01110", "10000", "11110", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000"],
	"8": ["01110", "10001", "01110", "10001", "01110"],
	"9": ["01110", "10001", "01111", "00001", "01110"],
	".": ["00000", "00000", "00000", "00110", "00110"],
	"G": ["01110", "10001", "10111", "10001", "01110"],
}

# Screen-pixel offsets, not affected by zoom or font scale changes. The index
# steps around this list while the G-load text is visible.
const JITTER_OFFSETS := [
	Vector2(2, -1), Vector2(-2, 1), Vector2(-1, -2), Vector2(1, 2),
	Vector2(2, 1), Vector2(-2, -1), Vector2(1, -2), Vector2(0, 2),
	Vector2(-1, 1), Vector2(2, 2), Vector2(-2, -1), Vector2(1, 1),
]


func _ready() -> void:
	_player = get_node_or_null(player_path)


func _process(delta: float) -> void:
	var visible_now := _current_g() >= visible_threshold_g
	if visible_now:
		_shake_time += delta
	else:
		_shake_time = 0.0
	queue_redraw()


func _current_g() -> float:
	if _player == null:
		return 0.0
	return float(_player.get("current_g"))


func _draw() -> void:
	var g_load := _current_g()
	if g_load < visible_threshold_g:
		return

	var text := "%.1fG" % g_load
	var glyph_height := GLYPH_H * pixel_scale
	var text_width := ((text.length() * CELL_ADVANCE) - 1.0) * pixel_scale
	# Upper-middle of the battle area: centre horizontally, 25% from the top
	# (three quarters up from the bottom).
	var center := Vector2(size.x * 0.5, size.y * 0.25)
	var shake: Vector2 = JITTER_OFFSETS[int(_shake_time / jitter_interval_s) % JITTER_OFFSETS.size()]
	var origin: Vector2 = center - Vector2(text_width * 0.5, glyph_height * 0.5) + shake
	_draw_text(text, origin, GamePalette.WHITE)


func _draw_text(text: String, origin: Vector2, color: Color) -> void:
	var cursor_x := origin.x
	for i in range(text.length()):
		var glyph: Array = GLYPHS.get(text[i], [])
		for row in range(glyph.size()):
			var bits: String = glyph[row]
			for col in range(bits.length()):
				if bits[col] == "1":
					draw_rect(Rect2(cursor_x + col * pixel_scale, origin.y + row * pixel_scale, pixel_scale, pixel_scale), color)
		cursor_x += CELL_ADVANCE * pixel_scale
