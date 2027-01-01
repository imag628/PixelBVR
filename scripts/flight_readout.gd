extends Control

## Minimal four-colour debug readout for flight testing. It reads the live
## FlightController properties and draws its own crisp 5x5 pixel font.

@export var player_path: NodePath
@export var weapon_state_path: NodePath
@export var cannon_manager_path: NodePath
@export var chaff_field_path: NodePath
## Shared-world local PvP gives P2 its own HUD instance pointing at the same
## ChaffField. The ChaffField stores P1 as "player" and P2 as "ai".
@export var chaff_owner: String = "player"
@export var pixel_scale: float = 5.0
## Replace KM/H with the Mach number from this fraction of the global
## supersonic reference speed (1250 km/h = Mach 1.0).
const MACH_DISPLAY_THRESHOLD := 0.9

var _player: Node
var _weapon_state: Node
var _cannon_manager: Node
var _chaff_field: Node

# 5x5 white-pixel glyphs; only the characters needed by the readout.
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
	"A": ["01110", "10001", "11111", "10001", "10001"],
	"B": ["11110", "10001", "11110", "10001", "11110"],
	"C": ["01110", "10001", "10000", "10001", "01110"],
	"D": ["11110", "10001", "10001", "10001", "11110"],
	"F": ["11111", "10000", "11110", "10000", "10000"],
	"G": ["01110", "10000", "10111", "10001", "01110"],
	"H": ["10001", "10001", "11111", "10001", "10001"],
	"K": ["10001", "10010", "11100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001"],
	"O": ["01110", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "11110", "10000", "10000"],
	"R": ["11110", "10001", "11110", "10010", "10001"],
	"S": ["01111", "10000", "01110", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "01110"],
	">": ["10000", "01000", "00100", "01000", "10000"],
	".": ["00000", "00000", "00000", "00110", "00110"],
	"s": ["01111", "10000", "01110", "00001", "11110"],
	"/": ["00001", "00010", "00100", "01000", "10000"],
}


func _ready() -> void:
	position = Vector2(32.0, 628.0)
	pixel_scale = 6.0
	_player = get_node_or_null(player_path)
	_weapon_state = get_node_or_null(weapon_state_path)
	_cannon_manager = get_node_or_null(cannon_manager_path)
	_chaff_field = get_node_or_null(chaff_field_path)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if _player == null:
		return
	var speed_kmh := float(_player.get("speed_kmh"))
	var throttle := roundi(float(_player.get("throttle_percent")))
	var afterburner := bool(_player.get("afterburner"))
	var missile := int(_player.get("missile_count"))
	var max_missile := int(_player.get("max_missile_count"))
	# Numeric fields keep their previous widths (SPD 4 digits, THR 3 digits) but
	# unused leading places are blank instead of showing zeroes. Nothing after
	# the field therefore shifts when the value gains a digit.
	# At full afterburner the white THR label stays, and only the numeric field
	# is replaced by a red "AB".
	var speed_line := _format_speed_text(speed_kmh)
	var lines: Array = []
	lines.append(speed_line)
	if not afterburner:
		lines.append(Loc.t("THR  %s", [_pad_with_blanks(throttle, 3)]))
	var line_pitch := pixel_scale * (9.0 if Loc.is_zh() else 8.0)
	var y := 0.0
	for line_index in range(lines.size()):
		var line: String = lines[line_index]
		# SPD/THR labels start one cell in, aligning with MSL/GUN labels after
		# the weapon-selection marker column.
		var label_x := UiFont.text_width("> ", pixel_scale)
		_draw_text(line, Vector2(label_x, y), GamePalette.WHITE)
		y += line_pitch
		if line_index == 0 and afterburner:
			_draw_afterburner_row(y)
			y += line_pitch
	# The arrow marks the selected weapon. GUN keeps its label during reload:
	# it displays the remaining seconds and blinks on/off every 0.25 s. There is
	# deliberately no TEMP column in this left status readout.
	var missile_selected := _weapon_state == null or not is_instance_valid(_weapon_state) or bool(_weapon_state.call("is_missile_selected"))
	var cannon_selected := _weapon_state != null and is_instance_valid(_weapon_state) and bool(_weapon_state.call("is_cannon_selected"))
	var gun_text := _format_gun_ammo_text(0)
	var gun_blink_visible := true
	if _cannon_manager != null and is_instance_valid(_cannon_manager):
		var state: Dictionary = _cannon_manager.call("get_cannon_state")
		if bool(state.get("reloading", false)):
			var remaining := float(state.get("reload_remaining", 0.0))
			# Two spaces after GUN put the value in column 6, the same column as
			# the missile count above (after the marker column in column 0).
			gun_text = Loc.t("GUN  %.1fs", [remaining])
			gun_blink_visible = int(floor(remaining / 0.25)) % 2 == 0
		else:
			# Right-align the ammo count in the same three-digit slot as the
			# 100-round default, so two-digit values shift right by one cell and
			# share the right edge of the MSL/CHF value columns.
			gun_text = _format_gun_ammo_text(int(state.get("ammo", 0)))
	_draw_weapon_row(y, missile_selected, Loc.t("MSL  %d/%d", [missile, max_missile]), true)
	y += line_pitch
	_draw_weapon_row(y, cannon_selected, gun_text, gun_blink_visible)
	y += line_pitch
	# Chaff: remaining count only (no "/max"), aligned with the other values.
	_draw_text(get_chaff_text(), Vector2(UiFont.text_width("> ", pixel_scale), y), GamePalette.WHITE)


func get_chaff_text() -> String:
	var remaining := 0
	if _chaff_field != null and is_instance_valid(_chaff_field):
		remaining = int(_chaff_field.call("get_remaining_charges", chaff_owner))
	return Loc.t("CHF   %d", [remaining])


func _format_gun_ammo_text(ammo: int) -> String:
	# Keep the three-digit ammo slot right-aligned: 100 stays put, while 99/0
	# shift right to share the same value-column right edge as MSL/CHF.
	return Loc.t("GUN  %3d", [maxi(ammo, 0)])


func _format_speed_text(speed_kmh: float) -> String:
	# The game's Mach 1 reference is the same global critical speed used by the
	# wave-drag model. Below 0.9 Mach the line stays exactly as before; from
	# that point a parenthesized Mach number replaces the KM/H unit.
	var mach := speed_kmh / GameConfig.SUPERSONIC_DRAG_START_KMH
	if mach >= MACH_DISPLAY_THRESHOLD:
		return Loc.t("SPD %s (M%.2f)", [_pad_with_blanks(roundi(speed_kmh), 4), mach])
	return Loc.t("SPD %s KM/H", [_pad_with_blanks(roundi(speed_kmh), 4)])


## Afterburner uses the same right edge as the English AB column. The Chinese
## "加力" is wider than "AB", so right-aligning it shifts it left and lines its
## right edge up with the GUN/CHF values below while "油门" stays put.
func _afterburner_layout() -> Dictionary:
	var label_x := UiFont.text_width("> ", pixel_scale)
	var prefix := Loc.t("THR   ")
	var ab := Loc.t("AB")
	# Measure the English "AB" without translation so the target right edge is
	# identical in both languages (x=300 at the default 6x HUD scale).
	var reference_ab_width := UiFont.font().get_string_size("AB", HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.pixel_size(pixel_scale)).x
	var right_x := label_x + UiFont.text_width(prefix, pixel_scale) + reference_ab_width
	return {
		"prefix": prefix,
		"prefix_x": label_x,
		"ab": ab,
		"ab_x": right_x - UiFont.text_width(ab, pixel_scale),
		"right_x": right_x,
	}


func _draw_afterburner_row(y: float) -> void:
	var layout := _afterburner_layout()
	_draw_text(str(layout["prefix"]), Vector2(float(layout["prefix_x"]), y), GamePalette.WHITE)
	_draw_text(str(layout["ab"]), Vector2(float(layout["ab_x"]), y), GamePalette.DARK_RED)


func _draw_weapon_row(y: float, selected: bool, text: String, show_text: bool) -> void:
	if selected:
		_draw_text(">", Vector2(0.0, y), GamePalette.WHITE)
	if show_text:
		_draw_text(text, Vector2(UiFont.text_width("> ", pixel_scale), y), GamePalette.WHITE)


func _pad_with_blanks(value: int, width: int) -> String:
	var digits := str(maxi(value, 0))
	if digits.length() >= width:
		return digits
	return " ".repeat(width - digits.length()) + digits


func _draw_text(text: String, origin: Vector2, color: Color) -> void:
	UiFont.draw_top_left(self, text, origin, pixel_scale, color)
