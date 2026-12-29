extends Control

## Lower-half status-bar debug readout for the enemy missile debug panel.
## Shows only the working state and MARGIN of the most recently launched enemy missile.
## This is a separate status block but is included in the shared UI shake.

@export var manager_path: NodePath
@export var pixel_scale: float = 5.0

var _manager: Node

const GLYPHS := {
	"A": ["01110", "10001", "11111", "10001", "10001"],
	"C": ["01111", "10000", "10000", "10000", "01111"],
	"D": ["11110", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "11110", "10000", "11111"],
	"G": ["01111", "10000", "10111", "10001", "01111"],
	"H": ["10001", "10001", "11111", "10001", "10001"],
	"I": ["01110", "00100", "00100", "00100", "01110"],
	"K": ["10001", "10010", "11100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001"],
	"O": ["01110", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "11110", "10000", "10000"],
	"Q": ["01110", "10001", "10001", "10101", "01010"],
	"R": ["11110", "10001", "11110", "10010", "10001"],
	"S": ["01111", "10000", "01110", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "01110"],
	"V": ["10001", "10001", "10001", "01010", "00100"],
	"W": ["10001", "10001", "10101", "10101", "01010"],
	"Y": ["10001", "01010", "00100", "00100", "00100"],
	"-": ["00000", "00000", "11111", "00000", "00000"],
	"+": ["00000", "00100", "11111", "00100", "00000"],
	".": ["00000", "00000", "00000", "00110", "00110"],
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


func _ready() -> void:
	_update_layout_position()
	pixel_scale = 6.0
	_manager = get_node_or_null(manager_path)
	if _manager == null:
		push_warning("EnemyMissileReadout: missing enemy missile manager")
	visible = GameSettings.debug_mode
	queue_redraw()


func _process(_delta: float) -> void:
	_update_layout_position()
	if visible != GameSettings.debug_mode:
		visible = GameSettings.debug_mode
	if not GameSettings.debug_mode:
		return
	queue_redraw()


func _update_layout_position() -> void:
	# Chinese labels use a taller row pitch in the flight readout. Keep the
	# missile debug block clear of that status block; English retains its
	# original placement. PvP keeps its smaller flight readout above this line.
	var target_y := 920.0 if Loc.is_zh() else 884.0
	if not is_equal_approx(position.y, target_y):
		position = Vector2(32.0, target_y)


func _draw() -> void:
	# Diagnostic readout only exists in the session-only debug mode.
	if not GameSettings.debug_mode:
		return
	if _manager == null:
		return
	var status := str(_manager.call("get_debug_status"))
	var line_pitch := (10.0 if Loc.is_zh() else 8.0) * pixel_scale
	_draw_text(Loc.t("ENEMY MSL"), Vector2.ZERO, GamePalette.WHITE)
	_draw_text(Loc.t("STATE  %s", [Loc.t(status)]), Vector2(0.0, line_pitch), GamePalette.WHITE)
	var metrics: Dictionary = _manager.call("get_debug_lock_metrics")
	var margin_text := "--"
	if bool(metrics.get("valid", false)):
		var margin := float(metrics.get("margin", 0.0))
		margin_text = ("+" if margin >= 0.0 else "") + ("%.1f" % margin)
	_draw_text(Loc.t("MARGIN %s", [margin_text]), Vector2(0.0, line_pitch * 2.0), GamePalette.WHITE)


func _draw_text(text: String, origin: Vector2, color: Color) -> void:
	UiFont.draw_top_left(self, text, origin, pixel_scale, color)
