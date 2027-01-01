extends SceneTree

## Android early-layout regression.
## Run:
##   godot --headless --fixed-fps 60 --path <project> --script tools/android_early_test.gd -- --android-preview
##
## Verifies the Android-only debug gesture, hidden PC-only entries, bilingual
## autoload availability, 1v1 mission settlement mount and the RADAR TEST
## touch CYCLE/LOCK buttons. No real device is required.

const FRAME_WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("ANDROID_EARLY ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _tap_menu(menu: Control, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = position
	menu.call("_gui_input", event)


func _run() -> void:
	if not AndroidLayout.is_android_layout():
		print("ANDROID_EARLY RESULT NEED -- --android-preview")
		quit(2)
		return
	GameSettings.load_settings_if_needed()
	GameSettings.debug_mode = false
	GameConfig.radar_test_mode = false
	GameSettings.touch_mode = true
	_check(root.get_node_or_null("Loc") != null, "localization autoload is present in the Android package")
	_check(GameSettings.get_action_key("radar_cycle") == KEY_Q and GameSettings.get_action_key("radar_lock") == KEY_X, "radar actions keep Q/X defaults in shared settings")
	_check(GameSettings.touch_mode, "Android preview/early build defaults Touch Mode on")
	var loc: Node = root.get_node("Loc")
	loc.call("set_language", "zh_CN")
	_check(str(loc.call("tr_display", "CYCLE")) == "切", "radar cycle touch label is the short Chinese character 切")
	_check(str(loc.call("tr_display", "LOCK")) == "锁", "radar lock touch label is the short Chinese character 锁")
	_check(str(loc.call("tr_display", "WEAPON")) == "武器", "weapon selection touch label is 武器")

	# 1. Android early menu: PC-only entries remain hidden; DEBUG is hidden until gesture.
	var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames(5)
	var ids: Array[String] = []
	for item_index in menu.call("_visible_item_indices"):
		ids.append(str(menu.get("ITEMS")[int(item_index)]["id"]))
	_check(not ids.has("aircrafts") and ids.has("lan"), "LAN is available while Aircrafts stays hidden on Android")
	_check(not ids.has("debug"), "DEBUG is hidden before the hidden gesture")
	_check(ids.has("quickstart") and ids.has("solo") and ids.has("settings") and ids.has("exit"), "Quickstart/Solo/Settings/Exit remain available on Android")
	_check(menu.get("_page") == 0, "menu starts on MAIN page")
	# LAN opens on Android and its setup fields request the virtual keyboard.
	var lan_button: Rect2 = menu.call("_button_rect", 2)
	_tap_menu(menu, lan_button.get_center())
	await process_frame
	var lan_name_edit: LineEdit = menu.get("_lan_name_edit") as LineEdit
	var lan_ip_edit: LineEdit = menu.get("_lan_ip_edit") as LineEdit
	var lan_port_edit: LineEdit = menu.get("_lan_port_edit") as LineEdit
	_check(int(menu.get("_page")) == 8, "Android LAN entry opens the LAN page")
	_check(lan_name_edit != null and lan_ip_edit != null and lan_port_edit != null and lan_name_edit.visible and lan_ip_edit.visible and lan_port_edit.visible, "Android LAN setup shows the YOUR NAME / IP / PORT fields")
	if lan_name_edit != null and lan_ip_edit != null and lan_port_edit != null:
		_check(lan_name_edit.virtual_keyboard_enabled and lan_ip_edit.virtual_keyboard_enabled and lan_port_edit.virtual_keyboard_enabled, "Android LAN setup fields request the virtual keyboard")
		_check(lan_name_edit.position == Rect2(485.0, 494.0, 760.0, 74.0).position and lan_ip_edit.position == Rect2(485.0, 812.0, 500.0, 74.0).position, "Android LAN fields use the shared LAN page layout")
	menu.call("_return_to_main")
	await process_frame
	# Centre of the small version label region (see VERSION_TAP_RECT in main_menu).
	var tap_pos := Vector2(560.0, 264.0)
	for tap_index in range(4):
		_tap_menu(menu, tap_pos)
		await process_frame
	_check(not bool(GameSettings.debug_mode) and menu.get("_page") == 0, "four version taps do not enable debug mode")
	_tap_menu(menu, tap_pos)
	await process_frame
	_check(bool(GameSettings.debug_mode), "five quick taps on the Android version label enable debug mode")
	_check(menu.get("_page") == 4, "the fifth version tap opens the DEBUG page directly")
	menu.call("_return_to_main")
	await process_frame
	ids.clear()
	for item_index in menu.call("_visible_item_indices"):
		ids.append(str(menu.get("ITEMS")[int(item_index)]["id"]))
	_check(ids.has("debug") and not ids.has("aircrafts") and ids.has("lan"), "after the gesture DEBUG appears, LAN remains available and Aircrafts stays hidden")
	menu.queue_free()
	await _frames(2)

	# 2. RADAR TEST on Android preview: touch buttons exist and drive the radar.
	GameSettings.debug_mode = true
	GameConfig.radar_test_mode = true
	GameConfig.ai_vs_ai_mode = false
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_player_aircraft_official = false
	GameConfig.selected_ai_aircraft_official = false
	var radar_scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(radar_scene)
	await _frames(4)
	var world := radar_scene.get_node(FRAME_WORLD)
	var radar: Node = world.get_node_or_null("RadarSystem")
	var touch: Control = radar_scene.get_node_or_null("TouchControls") as Control
	_check(radar != null and touch != null, "RADAR TEST mounts radar system and touch controls on Android preview")
	var rects: Dictionary = touch.call("_button_rects") if touch != null else {}
	_check(rects.has("radar_cycle") and rects.has("radar_lock"), "Android RADAR TEST adds CYCLE and LOCK touch buttons")
	if rects.has("radar_cycle"):
		var cycle_rect: Rect2 = rects["radar_cycle"]
		var lock_rect: Rect2 = rects["radar_lock"]
		_check(touch.call("_button_at", cycle_rect.get_center()) == "radar_cycle" and touch.call("_button_at", lock_rect.get_center()) == "radar_lock", "touch hit testing recognizes both radar buttons")
		_check(not cycle_rect.intersects(lock_rect), "CYCLE and LOCK touch buttons do not overlap each other")
		var fire_center: Vector2 = touch.call("_fire_center")
		var fire_radius: float = float(touch.call("_fire_radius"))
		_check(absf(cycle_rect.size.x - cycle_rect.size.y) < 1.0 and absf(lock_rect.size.x - lock_rect.size.y) < 1.0, "both radar touch buttons are square")
		_check(cycle_rect.size.x < 180.0 and cycle_rect.size.x > 120.0, "radar buttons are narrower near-square buttons (not the old 320x140 function size)")
		_check(is_equal_approx(cycle_rect.position.x, lock_rect.position.x) and lock_rect.position.y > cycle_rect.end.y, "radar buttons are stacked in one column with a gap")
		_check(cycle_rect.end.x < fire_center.x - fire_radius and lock_rect.end.x < fire_center.x - fire_radius, "radar buttons sit entirely to the left of the FIRE circle")
		_check(cycle_rect.get_center().y < fire_center.y and lock_rect.get_center().y > fire_center.y, "upper radar button is above the fire centre and lower button is below it")
		var overlaps_other := false
		for other_id in ["chaff", "chaff_right", "switch_weapon", "reload", "throttle_up", "throttle_down", "pause"]:
			if rects.has(other_id):
				var other_rect: Rect2 = rects[other_id]
				if cycle_rect.intersects(other_rect) or lock_rect.intersects(other_rect):
					overlaps_other = true
		_check(not overlaps_other, "radar buttons do not overlap any other touch control")
	await _frames(135)
	var cursor_before: Node2D = radar.call("get_cursor_target")
	_check(cursor_before != null, "after 2 s the Android preview radar has a tracked cursor")
	if cursor_before != null:
		touch.call("_press_button", 91, "radar_cycle")
		var cursor_after: Node2D = radar.call("get_cursor_target")
		_check(cursor_after != null and cursor_after != cursor_before, "touching CYCLE moves the radar cursor clockwise")
		touch.call("_press_button", 92, "radar_lock")
		_check(radar.call("get_fourth_target") == cursor_after, "touching LOCK makes the current cursor the fourth target")
	radar_scene.queue_free()
	await _frames(2)

	# 3. Shared feature selection: 1v1 mission settlement is mounted on Android.
	GameConfig.radar_test_mode = false
	GameConfig.ai_vs_ai_mode = false
	var solo_scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(solo_scene)
	await _frames(4)
	_check(solo_scene.get_node_or_null("MatchResultController") != null, "1v1 MISSION ACCOMPLISHED settlement is mounted in the Android early build")
	solo_scene.queue_free()
	await _frames(2)

	GameConfig.radar_test_mode = false
	GameSettings.debug_mode = false
	print("ANDROID_EARLY RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
