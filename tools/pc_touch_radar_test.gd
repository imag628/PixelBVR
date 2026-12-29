extends SceneTree

## PC Touch Mode radar-control regression.
## Run: godot --headless --fixed-fps 60 --path <project> --script tools/pc_touch_radar_test.gd
##
## The square CYCLE/LOCK radar buttons are part of Touch Controls, so they must
## appear on PC when Touch Mode is ON (same layout as Android) and stay hidden
## on a normal PC battle with Touch Mode OFF.

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("PC_TOUCH_RADAR ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _new_scene() -> Control:
	GameConfig.radar_test_mode = true
	GameConfig.ai_vs_ai_mode = false
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_player_aircraft_official = false
	GameConfig.selected_ai_aircraft_official = false
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	return scene


func _run() -> void:
	if AndroidLayout.is_android_layout():
		print("PC_TOUCH_RADAR RESULT NEED normal PC context (no --android-preview)")
		quit(2)
		return
	GameSettings.load_settings_if_needed()
	GameSettings.debug_mode = false
	GameConfig.radar_test_mode = false
	var loc: Node = root.get_node("Loc")
	loc.call("set_language", "zh_CN")
	_check(str(loc.call("tr_display", "CYCLE")) == "切" and str(loc.call("tr_display", "LOCK")) == "锁", "short radar labels are 切 and 锁 in Chinese on PC too")
	_check(str(loc.call("tr_display", "WEAPON")) == "武器", "weapon touch label is 武器 on PC too")

	# PC + Touch Mode ON + RADAR TEST: same square stacked buttons as Android.
	GameSettings.touch_mode = true
	var scene: Control = await _new_scene()
	var touch: Control = scene.get_node_or_null("TouchControls") as Control
	_check(touch != null and touch.visible and bool(touch.call("_is_active")), "PC Touch Mode ON shows TouchControls in RADAR TEST")
	var rects: Dictionary = touch.call("_button_rects") if touch != null else {}
	_check(rects.has("radar_cycle") and rects.has("radar_lock"), "PC Touch Mode ON shows the radar CYCLE and LOCK buttons")
	if rects.has("radar_cycle"):
		var cycle_rect: Rect2 = rects["radar_cycle"]
		var lock_rect: Rect2 = rects["radar_lock"]
		var fire_center: Vector2 = touch.call("_fire_center")
		var fire_radius: float = float(touch.call("_fire_radius"))
		_check(absf(cycle_rect.size.x - cycle_rect.size.y) < 1.0 and absf(lock_rect.size.x - lock_rect.size.y) < 1.0, "PC radar touch buttons are square (132x132 at PC scale)")
		_check(is_equal_approx(cycle_rect.position.x, lock_rect.position.x) and lock_rect.position.y > cycle_rect.end.y, "PC radar buttons stack vertically with a gap")
		_check(cycle_rect.end.x < fire_center.x - fire_radius and lock_rect.end.x < fire_center.x - fire_radius, "PC radar buttons sit entirely left of the FIRE circle")
		_check(cycle_rect.get_center().y < fire_center.y and lock_rect.get_center().y > fire_center.y, "PC radar buttons sit one above and one below the fire centre")
		var overlaps_other := false
		for other_id in ["chaff", "chaff_right", "switch_weapon", "reload", "throttle_up", "throttle_down", "pause"]:
			if rects.has(other_id):
				var other_rect: Rect2 = rects[other_id]
				if cycle_rect.intersects(other_rect) or lock_rect.intersects(other_rect):
					overlaps_other = true
		_check(not overlaps_other, "PC radar touch buttons do not overlap any other touch control")
		_check(touch.call("_button_at", cycle_rect.get_center()) == "radar_cycle" and touch.call("_button_at", lock_rect.get_center()) == "radar_lock", "PC mouse hit testing recognizes both radar controls")
		# Functional: after 2 s tracking, clicking should cycle/lock like Q/X.
		await _frames(132)
		var radar: Node = scene.get_node(WORLD + "RadarSystem")
		var cursor_before: Node2D = radar.call("get_cursor_target")
		if cursor_before != null:
			touch.call("_press_button", 71, "radar_cycle")
			var cursor_after: Node2D = radar.call("get_cursor_target")
			_check(cursor_after != null and cursor_after != cursor_before, "PC touch CYCLE moves the radar cursor clockwise")
			touch.call("_press_button", 72, "radar_lock")
			_check(radar.call("get_fourth_target") == cursor_after, "PC touch LOCK makes the cursor target the fourth target")
		else:
			_check(false, "PC radar test has a cursor after 2 s tracking")
	scene.queue_free()
	await _frames(2)

	# PC + Touch Mode OFF: TouchControls (and radar touch buttons) stay hidden.
	GameSettings.touch_mode = false
	var scene_off: Control = await _new_scene()
	var touch_off: Control = scene_off.get_node_or_null("TouchControls") as Control
	_check(touch_off != null and not touch_off.visible and not bool(touch_off.call("_is_active")), "PC Touch Mode OFF hides TouchControls and the radar touch buttons")
	scene_off.queue_free()
	await _frames(2)

	GameSettings.touch_mode = false
	GameConfig.radar_test_mode = false
	GameSettings.debug_mode = false
	print("PC_TOUCH_RADAR RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
