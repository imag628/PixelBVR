extends Control

## Small left-sidebar diagnostic readout for the scripted enemy AI. Shows the
## current big state/defense mode, reaction/debounce timers, warnings, missiles,
## gun aim/error/heat and precomputed defense references. Purely diagnostic.

@export var enemy_path: NodePath


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = GameSettings.debug_mode
	set_process(true)


func _process(_delta: float) -> void:
	if visible != GameSettings.debug_mode:
		visible = GameSettings.debug_mode
	if not GameSettings.debug_mode:
		return
	queue_redraw()


func _draw() -> void:
	# Diagnostic HUD exists only in the session-only debug mode.
	if not GameSettings.debug_mode:
		return
	var enemy := get_node_or_null(enemy_path)
	if enemy == null or not is_instance_valid(enemy):
		return
	if not bool(enemy.get("alive")):
		return
	var ai = enemy.get("ai_controller")
	if ai == null or not is_instance_valid(ai) or not ai.has_method("get_debug_snapshot"):
		return
	var d: Dictionary = ai.call("get_debug_snapshot")
	var font := UiFont.font()
	var font_size := 20 if Loc.is_zh() else 12
	var line_pitch := 24.0 if Loc.is_zh() else 15.0
	var color := Color(0.72, 0.86, 1.0, 0.95)
	var x := 20.0
	var y := 1125.0
	var pending_state := Loc.t(str(d.get("pending_state", "-")))
	var defense_mode := Loc.t(str(d.get("defense_mode", "-")))
	var last_known_kind := Loc.t(str(d.get("last_known_kind", "-")))
	var lines := [
		Loc.t("AI %s · %s", [Loc.t(str(d.get("difficulty", "-"))), Loc.t(str(d.get("state", "-")))]),
		Loc.t("PEND %s %.2f  DEFP %s %.2f  MODE %s", [pending_state, float(d.get("pending_remaining", 0.0)), _yn(d.get("defense_pending", false)), float(d.get("defense_pending_remaining", 0.0)), defense_mode]),
		Loc.t("LOCK %s  GHOST %s  VIS %s  WHITE %s  RED %d/%d", [_yn(d.get("own_lock", false)), _yn(d.get("ghost_active", false)), _yn(d.get("visual_active", false)), _yn(d.get("white_warning", false)), int(d.get("red_warning_count", 0)), int(d.get("defense_warning_count", 0))]),
		Loc.t("MSL %d  EFF %d  APP %s  BITE %s  ERR %.2f  SHR %.3f", [int(d.get("ammo", 0)), int(d.get("effective_missiles", 0)), _yn(d.get("own_approach", false)), _yn(d.get("gun_bite", false)), float(d.get("gun_error_deg", 0.0)), float(d.get("gun_error_shrink", 1.0))]),
		Loc.t("HEATOK %s  SIDE %s  CTRL %s  CHF %s/%d", [_yn(d.get("gun_heat_allowed", false)), _yn(d.get("side_on", false)), _yn(d.get("control_distance", false)), _yn(d.get("chaff_round_active", false)), int(d.get("chaff_round_remaining", 0))]),
		Loc.t("PREF %.1f-%.1f km  ESC %.1f km  TSAFE %.1f s", [float(d.get("preferred_low_km", 0.0)), float(d.get("preferred_high_km", 0.0)), float(d.get("escape_distance_km", 0.0)), float(d.get("safe_escape_seconds", 0.0))]),
		Loc.t("MEM %s  HINT %.1f  FIGHTED %s", [last_known_kind, float(d.get("hint_timer", 0.0)), _yn(d.get("gunfight_started", false))]),
	]
	for i in range(lines.size()):
		draw_string(font, Vector2(x, y + i * line_pitch), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _yn(value: Variant) -> String:
	return Loc.t("YES" if bool(value) else "NO")
