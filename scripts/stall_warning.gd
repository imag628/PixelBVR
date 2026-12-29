extends Control

## Screen-space deep-stall warning. Shows "STALL : 5s" down to "STALL : 1s"
## (whole seconds, rounded up) while the aircraft is in deep stall. The text is
## centered by the real rendered string width on the battle-area horizontal
## center, one line above the G-load HUD. Same pixel font/jitter as before.

@export var player_path: NodePath
@export var pixel_scale: float = 8.0
@export var jitter_interval_s: float = 0.035

var _player: Node
var _shake_time: float = 0.0

const GLYPH_H := 5
const CELL_ADVANCE := 6.0
## Vertical gap from the G-load line centre. Fusion at pixel_scale 8 has a
## 48px cap height, so 72px leaves a clear 24px gap instead of touching.
const LINE_PITCH_PX := 72.0

const GLYPHS := {
	"S": ["01111", "10000", "01110", "00001", "11110"],
	"s": ["01111", "10000", "01110", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100"],
	"A": ["01110", "10001", "11111", "10001", "10001"],
	"L": ["10000", "10000", "10000", "10000", "11111"],
	":": ["00000", "00100", "00100", "00000", "00100"],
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
}

const JITTER_OFFSETS := [
	Vector2(2, -1), Vector2(-2, 1), Vector2(-1, -2), Vector2(1, 2),
	Vector2(2, 1), Vector2(-2, -1), Vector2(1, -2), Vector2(0, 2),
	Vector2(-1, 1), Vector2(2, 2), Vector2(-2, -1), Vector2(1, 1),
]


func _ready() -> void:
	_player = get_node_or_null(player_path)


func _is_deep_stalled() -> bool:
	return _player != null and bool(_player.get("alive")) and bool(_player.get("deep_stalled"))


func _remaining_seconds() -> float:
	if _player == null:
		return 0.0
	return float(_player.get("deep_stall_time_remaining"))


func _process(delta: float) -> void:
	if _is_deep_stalled():
		_shake_time += delta
	else:
		_shake_time = 0.0
	queue_redraw()


func _draw() -> void:
	if not _is_deep_stalled():
		return

	var seconds_left := maxi(int(ceil(maxf(_remaining_seconds(), 0.0))), 0)
	var text := Loc.t("STALL : %ds", [seconds_left])
	var glyph_height := UiFont.pixel_height(pixel_scale)
	var text_width := UiFont.text_width(text, pixel_scale)
	# GLoadReadout sits at 25% of the battle height; one line (48 px) above it.
	# Centering uses the full "STALL : Ns" width, including digit/colon cells.
	var center := Vector2(size.x * 0.5, size.y * 0.25 - LINE_PITCH_PX)
	var shake: Vector2 = JITTER_OFFSETS[int(_shake_time / jitter_interval_s) % JITTER_OFFSETS.size()]
	var origin: Vector2 = center - Vector2(text_width * 0.5, glyph_height * 0.5) + shake
	_draw_text(text, origin, GamePalette.WHITE)


func _draw_text(text: String, origin: Vector2, color: Color) -> void:
	UiFont.draw_top_left(self, text, origin, pixel_scale, color)
