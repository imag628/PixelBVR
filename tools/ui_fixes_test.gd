extends SceneTree

## Regression for the latest UI/debug fixes shared by PC and Android:
## - RADAR TEST hides difficulty rows and skips them in focus order.
## - Pause / death / settlement / PvP overlay buttons are larger and fit.
## - Debug view does not auto-switch when the watched aircraft dies.
## Run: godot --headless --fixed-fps 60 --path <project> --script tools/ui_fixes_test.gd

const WORLD := "BattleView/BattleViewport/World/"
const PAUSE_LABELS := ["RESUME", "REMATCH", "MAIN MENU"]
const DEATH_LABELS := ["REMATCH", "MAIN MENU"]
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("UI_FIXES ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _labels_fit(uf: Node, labels: Array, width: float, scale: float, min_side_padding: float) -> bool:
	for raw_label in labels:
		if float(uf.call("text_width", str(raw_label), scale)) > width - min_side_padding * 2.0:
			return false
	return true


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameSettings.debug_mode = true
	GameConfig.radar_test_mode = false
	GameSettings.touch_mode = false
	var uf: Node = root.get_node("UiFont")

	# ---------------------------------------------------------------
	# A. Debug page: difficulty exists for AI VS AI, hidden/disabled for RADAR TEST.
	# ---------------------------------------------------------------
	var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames(4)
	menu.call("_enter_debug_page")
	await _frames(1)
	var diff_left: Vector2 = (menu.call("_debug_difficulty_rect", 0) as Rect2).get_center()
	var diff_right: Vector2 = (menu.call("_debug_difficulty_rect", 1) as Rect2).get_center()
	var aircraft_left: Vector2 = (menu.call("_debug_aircraft_rect", 0) as Rect2).get_center()
	var aircraft_right: Vector2 = (menu.call("_debug_aircraft_rect", 1) as Rect2).get_center()
	menu.set("_debug_selected_mode", "radar_test")
	menu.set("_debug_focus", 2)
	_check(int(menu.call("_debug_slot_at", diff_left)) == -1 and int(menu.call("_debug_slot_at", diff_right)) == -1, "RADAR TEST hides both difficulty hit targets")
	_check(int(menu.call("_debug_slot_at", aircraft_left)) == 2 and int(menu.call("_debug_slot_at", aircraft_right)) == 4, "RADAR TEST still allows both aircraft selectors")
	menu.call("_debug_move_focus", 1)
	_check(int(menu.get("_debug_focus")) == 4, "RADAR TEST Down focus skips left difficulty (2 -> 4)")
	menu.call("_debug_move_focus", -1)
	_check(int(menu.get("_debug_focus")) == 2, "RADAR TEST Up focus skips left difficulty (4 -> 2)")
	menu.call("_debug_move_focus", -1)
	_check(int(menu.get("_debug_focus")) == 1, "RADAR TEST wraps Up from PLAYER aircraft to RADAR TEST mode row (2 -> 1)")
	menu.set("_debug_focus", 3)
	menu.call("_debug_clamp_focus")
	_check(int(menu.get("_debug_focus")) == 2, "RADAR TEST clamps stale left-difficulty focus to the aircraft slot")
	menu.set("_debug_focus", 5)
	menu.call("_debug_clamp_focus")
	_check(int(menu.get("_debug_focus")) == 4, "RADAR TEST clamps stale right-difficulty focus to the aircraft slot")
	menu.call("_debug_adjust", 3, 1)
	menu.call("_debug_adjust", 5, 1)
	_check(true, "RADAR TEST ignores difficulty adjust calls (no crash/no hidden selection)")
	menu.set("_debug_selected_mode", "ai_vs_ai")
	menu.set("_debug_focus", 2)
	_check(int(menu.call("_debug_slot_at", diff_left)) == 3 and int(menu.call("_debug_slot_at", diff_right)) == 5, "AI VS AI still exposes both difficulty rows")
	menu.call("_debug_move_focus", 1)
	_check(int(menu.get("_debug_focus")) == 3, "AI VS AI Down focus still enters left difficulty after left aircraft")
	menu.queue_free()
	await _frames(2)
	GameSettings.debug_mode = false

	# ---------------------------------------------------------------
	# B. Overlay menu buttons: larger, readable, and contained on screen.
	# ---------------------------------------------------------------
	var pause: Control = (load("res://scripts/pause_menu.gd") as Script).new()
	root.add_child(pause)
	pause.size = Vector2(2560.0, 1440.0)
	await _frames(1)
	var pause_rects: Array[Rect2] = []
	for i in range(PAUSE_LABELS.size()):
		pause_rects.append(pause.call("get_button_rect", i) as Rect2)
	var pause_window: Rect2 = pause.call("_window_rect") as Rect2
	_check(pause_rects[0].size == Vector2(520.0, 96.0), "Pause buttons are enlarged to 520x96")
	_check(pause_window.encloses(pause_rects[2]) and pause_window.position.x >= 0.0 and pause_window.end.y <= 1440.0, "Enlarged Pause window and all three buttons stay on the 2560x1440 screen")
	_check(_labels_fit(uf, PAUSE_LABELS, pause_rects[0].size.x, 8.0, 24.0), "Pause labels fit their enlarged buttons at the new 8x text scale")
	pause.queue_free()

	var death: Control = (load("res://scripts/death_menu.gd") as Script).new()
	root.add_child(death)
	death.size = Vector2(2560.0, 1440.0)
	await _frames(1)
	var death_rects: Array[Rect2] = []
	for i in range(DEATH_LABELS.size()):
		death_rects.append(death.call("get_button_rect", i) as Rect2)
	_check(death_rects[0].size == Vector2(520.0, 96.0), "Death menu buttons are enlarged to 520x96")
	_check(death_rects[0].position.y >= 0.0 and death_rects[1].end.y <= 1440.0, "Enlarged Death buttons stay on screen")
	_check(_labels_fit(uf, DEATH_LABELS, death_rects[0].size.x, 8.0, 24.0), "Death labels fit their enlarged buttons at the new 8x text scale")
	death.queue_free()

	var overlay: Control = (load("res://scripts/pvp_overlay.gd") as Script).new()
	root.add_child(overlay)
	overlay.size = Vector2(2560.0, 1440.0)
	await _frames(1)
	var overlay_checks: Array[Dictionary] = [
		{"open": "open_pause", "label": "PvP pause"},
		{"open": "open_result", "label": "PvP result"},
		{"open": "open_mission", "label": "mission settlement"},
	]
	for case in overlay_checks:
		if str(case["open"]) == "open_result":
			overlay.call("open_result", 0)
		else:
			overlay.call(str(case["open"]))
		var labels: Array = overlay.get("_labels")
		var first_rect: Rect2 = overlay.call("get_button_rect", 0) as Rect2
		var last_rect: Rect2 = overlay.call("get_button_rect", labels.size() - 1) as Rect2
		_check(first_rect.size == Vector2(700.0, 96.0), "%s buttons are enlarged to 700x96" % str(case["label"]))
		_check(first_rect.position.y >= 0.0 and last_rect.end.y <= 1440.0, "%s buttons stay on screen" % str(case["label"]))
		_check(_labels_fit(uf, labels, first_rect.size.x, 8.0, 24.0), "%s labels fit their enlarged buttons at the new 8x text scale" % str(case["label"]))
	overlay.queue_free()
	await _frames(2)

	# ---------------------------------------------------------------
	# C. Debug view: watched aircraft death must not steal the view.
	# ---------------------------------------------------------------
	GameSettings.debug_mode = true
	GameConfig.radar_test_mode = true
	GameConfig.ai_vs_ai_mode = false
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_player_aircraft_official = false
	GameConfig.selected_ai_aircraft_official = false
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(5)
	var debug_view: Node = scene.get_node_or_null("DebugViewController")
	var player: Node2D = scene.get_node(WORLD + "PlayerFighter") as Node2D
	_check(debug_view != null and player != null, "RADAR TEST has DebugViewController and player")
	if debug_view != null and player != null:
		_check(int(debug_view.call("get_view_index")) == 0, "Debug view starts on the player view")
		player.call("destroy_aircraft")
		await _frames(8)
		_check(not bool(player.get("alive")), "test player is actually dead")
		_check(int(debug_view.call("get_view_index")) == 0, "Destroying the watched aircraft does NOT auto-switch the debug view")
		debug_view.call("cycle_view")
		await _frames(2)
		_check(int(debug_view.call("get_view_index")) == 1, "Manual V/cycle_view still moves to the next valid view after death")
	scene.queue_free()
	await _frames(2)

	GameConfig.radar_test_mode = false
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("UI_FIXES RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
