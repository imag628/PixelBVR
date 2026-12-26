extends Control

## Screen-space carrier-lock HUD for the 1v1 target.
## LOCKED: white solid bearing line (180 px, longer than the 160 px radar
## indicator dashes) and a 35 px pixel-font distance readout ("12.4 KM") at the
## lower centre of the battle area. GHOST: both use the ghost position and fade
## linearly over 2 s (independent of the minimap "+", which keeps fading for
## 5 s). No lock/ghost: nothing is drawn.

@export var player_path: NodePath
@export var tracker_path: NodePath
@export var bearing_line_length_px: float = 180.0
@export var bearing_line_width_px: float = 4.0
@export var ghost_fade_seconds: float = 2.0
@export var pixel_scale: float = 7.0
@export var distance_vertical_fraction: float = 0.75
## Target model name is smaller than the distance readout and sits below it.
@export var target_name_pixel_scale: float = 4.0
@export var target_name_gap_px: float = 10.0

var _player: Node2D
var _tracker: Node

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
	"A": ["01110", "10001", "11111", "10001", "10001"],
	"B": ["11110", "10001", "11110", "10001", "11110"],
	"C": ["01110", "10001", "10000", "10001", "01110"],
	"D": ["11110", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "11110", "10000", "11111"],
	"F": ["11111", "10000", "11110", "10000", "10000"],
	"G": ["01110", "10001", "10000", "10011", "01111"],
	"H": ["10001", "10001", "11111", "10001", "10001"],
	"I": ["01110", "00100", "00100", "00100", "01110"],
	"J": ["00111", "00010", "00010", "10010", "01100"],
	"K": ["10001", "10010", "11100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001"],
	"O": ["01110", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "11110", "10000", "10000"],
	"Q": ["01110", "10001", "10001", "10101", "01110"],
	"R": ["11110", "10001", "11110", "10010", "10001"],
	"S": ["01111", "10000", "01110", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "01110"],
	"V": ["10001", "10001", "10001", "01010", "00100"],
	"W": ["10001", "10001", "10101", "10101", "01010"],
	"X": ["10001", "01010", "00100", "01010", "10001"],
	"Y": ["10001", "01010", "00100", "00100", "00100"],
	"Z": ["11111", "00001", "00010", "00100", "11111"],
	"-": ["00000", "00000", "11111", "00000", "00000"],
	" ": [],
}


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node2D
	_tracker = get_node_or_null(tracker_path)
	if _player == null or _tracker == null:
		push_warning("LockHud: missing player or tracker node")


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if _player == null or _tracker == null:
		return
	# One atomic render-time snapshot: never combine a stale state with a
	# dead/zero target position (which caused a one-frame bogus bearing line).
	var snapshot: Dictionary = _tracker.call("get_display_snapshot")
	if not bool(snapshot.get("visible", false)):
		return
	var state := int(snapshot["state"])

	var alpha := 1.0
	if state == 2:
		alpha = clampf(1.0 - float(snapshot["ghost_age"]) / ghost_fade_seconds, 0.0, 1.0)
	if alpha <= 0.0:
		return
	var color := Color(1.0, 1.0, 1.0, alpha)

	var target_world: Vector2 = snapshot["position"]
	var origin: Vector2 = _player.get_global_transform_with_canvas().origin
	var direction := target_world - _player.global_position
	if direction.is_zero_approx():
		direction = Vector2.UP.rotated(_player.global_rotation)
	direction = direction.normalized()

	draw_line(origin, origin + direction * bearing_line_length_px, color, bearing_line_width_px, false)

	var distance_km := _player.global_position.distance_to(target_world) / GameUnits.PIXELS_PER_KM
	var text := "%.1f KM" % distance_km
	var glyph_height := GLYPH_H * pixel_scale
	var text_width := ((text.length() * CELL_ADVANCE) - 1.0) * pixel_scale
	var text_origin := Vector2(
		size.x * 0.5 - text_width * 0.5,
		size.y * distance_vertical_fraction - glyph_height * 0.5
	)
	_draw_text(text, text_origin, color)
	# Target model name below the distance readout, smaller and faded with the
	# same color/alpha. Only the locked/ghost snapshot is visible here, so it
	# disappears together with the distance text when the lock is lost.
	var target_name := _display_model_name(str(snapshot.get("target_name", "")))
	if not target_name.is_empty():
		var name_scale := target_name_pixel_scale
		var name_height := GLYPH_H * name_scale
		var name_width := ((target_name.length() * CELL_ADVANCE) - 1.0) * name_scale
		var distance_bottom := size.y * distance_vertical_fraction + glyph_height * 0.5
		var name_center_y := distance_bottom + target_name_gap_px + name_height * 0.5
		var name_origin := Vector2(
			size.x * 0.5 - name_width * 0.5,
			name_center_y - name_height * 0.5
		)
		_draw_text(target_name, name_origin, color, name_scale)


func _display_model_name(raw_name: String) -> String:
	var upper := raw_name.strip_edges().to_upper()
	var cleaned := ""
	for i in range(upper.length()):
		var ch := upper[i]
		if GLYPHS.has(ch):
			cleaned += ch
	return cleaned


func _draw_text(text: String, origin: Vector2, color: Color, glyph_scale: float = pixel_scale) -> void:
	var cursor_x := origin.x
	for i in range(text.length()):
		var glyph: Array = GLYPHS.get(text[i], [])
		for row in range(glyph.size()):
			var bits: String = glyph[row]
			for col in range(bits.length()):
				if bits[col] == "1":
					draw_rect(Rect2(cursor_x + col * glyph_scale, origin.y + row * glyph_scale, glyph_scale, glyph_scale), color)
		cursor_x += CELL_ADVANCE * glyph_scale
