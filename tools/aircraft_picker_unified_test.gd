extends SceneTree

## One generic aircraft picker for Solo/Debug/PvP/LAN entry points.
## Run: godot --headless --fixed-fps 60 --path . --script tools/aircraft_picker_unified_test.gd

var failures: Array[String] = []
var _menu_script: Script


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("PICKER ", "PASS " if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _open(menu: Control, side: int, context: int, target_label: String, allow_custom: bool) -> void:
	menu.call("_open_solo_aircraft_picker", side, context)
	_check(int(menu.get("_page")) == int(_menu_script.Page.SOLO_AIRCRAFT), "%s: opens the same SOLO_AIRCRAFT page" % target_label)
	_check(str(menu.get("_aircraft_picker_target_label")) == target_label, "%s: target caption %s" % [target_label, target_label])
	_check(bool(menu.get("_aircraft_picker_allow_custom")) == allow_custom, "%s: custom column availability %s" % [target_label, str(allow_custom)])
	_check(bool(menu.get("_aircraft_picker_on_chosen").is_valid()) and bool(menu.get("_aircraft_picker_on_cancel").is_valid()), "%s: generic callbacks are registered" % target_label)
	_check(not menu.get("_solo_pick_back_hover") and int(menu.get("_solo_pick_hover_index")) == -1, "%s: generic page starts with clean hover state" % target_label)


func _choose_official(menu: Control, target_id: String) -> void:
	var ids: Array = menu.call("_solo_pick_ids", 0)
	var index := ids.find(target_id)
	_check(index >= 0, "official list contains %s for selection" % target_id)
	if index >= 0:
		menu.call("_choose_solo_aircraft", 0, index)


func _run() -> void:
	var watchdog := create_timer(20.0, true, false, true)
	watchdog.timeout.connect(func() -> void:
		print("PICKER RESULT FAILURES: WATCHDOG TIMEOUT")
		quit(1)
	)
	GameSettings.load_settings_if_needed()
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	GameConfig.reload()
	_menu_script = load("res://scripts/main_menu.gd")
	var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames(3)
	_check(_menu_script.AIRCRAFT_PICKER_TITLE == "SELECT AIRCRAFT", "all entries share the SELECT AIRCRAFT title constant")
	_check(_menu_script.AIRCRAFT_PICKER_HINT == "CLICK AIRCRAFT TO SELECT   ·   ESC TO CANCEL", "all entries share the same interaction hint")
	var official_ids: Array = menu.call("_solo_pick_ids", 0)
	_check(official_ids.has("f35a_current") and official_ids.has("su35s"), "the official column still lists the full official roster")

	# SOLO: player + AI, custom allowed.
	_open(menu, 0, 0, "FOR PLAYER AIRCRAFT", true)
	_choose_official(menu, "su35s")
	_check(GameConfig.selected_player_aircraft_id == "su35s" and GameConfig.selected_player_aircraft_official, "Solo player choice is saved through the generic callback")
	_check(int(menu.get("_page")) == int(_menu_script.Page.SOLO), "Solo player choice returns to SOLO")
	_check(not bool(menu.get("_aircraft_picker_on_chosen").is_valid()) and not bool(menu.get("_aircraft_picker_on_cancel").is_valid()), "callbacks clear after a selection")
	_open(menu, 1, 0, "FOR AI AIRCRAFT", true)
	_choose_official(menu, "f35a_current")
	_check(GameConfig.selected_ai_aircraft_id == "f35a_current" and GameConfig.selected_ai_aircraft_official, "Solo AI choice is saved through the same callback shape")
	_check(int(menu.get("_page")) == int(_menu_script.Page.SOLO), "Solo AI choice returns to SOLO")

	# DEBUG: left AI / right AI, still the same page.
	_open(menu, 0, 1, "FOR LEFT AI AIRCRAFT", true)
	_choose_official(menu, "su35s")
	_check(str(menu.get("_debug_left_aircraft_id")) == "su35s" and bool(menu.get("_debug_left_aircraft_official")), "Debug LEFT AI choice is saved")
	_check(int(menu.get("_page")) == int(_menu_script.Page.DEBUG) and int(menu.get("_debug_focus")) == 2, "Debug LEFT AI choice returns to the left AI slot")
	_open(menu, 1, 1, "FOR RIGHT AI AIRCRAFT", true)
	_choose_official(menu, "f35a_current")
	_check(str(menu.get("_debug_right_aircraft_id")) == "f35a_current" and bool(menu.get("_debug_right_aircraft_official")), "Debug RIGHT AI choice is saved")
	_check(int(menu.get("_page")) == int(_menu_script.Page.DEBUG) and int(menu.get("_debug_focus")) == 4, "Debug RIGHT AI choice returns to the right AI slot")

	# PVP: the two human players. This used to show the wrong 'LEFT AI' title.
	_open(menu, 0, 3, "FOR PVP PLAYER 1 AIRCRAFT", true)
	_choose_official(menu, "su35s")
	_check(PvpConfig.p1_aircraft_id == "su35s" and PvpConfig.p1_aircraft_official, "PvP player 1 choice is saved")
	_check(int(menu.get("_page")) == int(_menu_script.Page.PVP), "PvP player 1 returns to PVP")
	_open(menu, 1, 3, "FOR PVP PLAYER 2 AIRCRAFT", true)
	_choose_official(menu, "f35a_current")
	_check(PvpConfig.p2_aircraft_id == "f35a_current" and PvpConfig.p2_aircraft_official, "PvP player 2 choice is saved")
	_check(int(menu.get("_page")) == int(_menu_script.Page.PVP), "PvP player 2 returns to PVP")

	# LAN: same page, official-only is a network availability rule (no custom column).
	_open(menu, 0, 2, "FOR LAN PLAYER AIRCRAFT  ·  OFFICIAL ONLY", false)
	_check(menu.call("_solo_pick_item_count", 1) == 0, "LAN keeps its official-only network pool (custom column has no selectable entries)")
	menu.call("_close_solo_aircraft_picker")
	_check(int(menu.get("_page")) == int(_menu_script.Page.LAN), "LAN cancel returns to LAN")
	_check(not bool(menu.get("_aircraft_picker_on_chosen").is_valid()) and not bool(menu.get("_aircraft_picker_on_cancel").is_valid()), "cancel clears generic callbacks")

	# Cancel callbacks return to the originating page for each non-LAN context.
	_open(menu, 0, 0, "FOR PLAYER AIRCRAFT", true)
	menu.call("_close_solo_aircraft_picker")
	_check(int(menu.get("_page")) == int(_menu_script.Page.SOLO), "Solo cancel returns to SOLO")
	_open(menu, 1, 1, "FOR RIGHT AI AIRCRAFT", true)
	menu.call("_close_solo_aircraft_picker")
	_check(int(menu.get("_page")) == int(_menu_script.Page.DEBUG) and int(menu.get("_debug_focus")) == 4, "Debug cancel returns to the originating AI slot")
	_open(menu, 1, 3, "FOR PVP PLAYER 2 AIRCRAFT", true)
	menu.call("_close_solo_aircraft_picker")
	_check(int(menu.get("_page")) == int(_menu_script.Page.PVP), "PvP cancel returns to PVP")

	# Keyboard confirm uses the same focused selection/callback path.
	_open(menu, 0, 0, "FOR PLAYER AIRCRAFT", true)
	var focus := int(menu.get("_solo_pick_focus_list"))
	var ids: Array = menu.call("_solo_pick_ids", focus)
	var wanted := ids.find("f35a_current")
	if wanted >= 0:
		menu.call("_solo_pick_select_index", wanted)
	menu.call("_solo_pick_choose_selected")
	_check(GameConfig.selected_player_aircraft_id == "f35a_current" and int(menu.get("_page")) == int(_menu_script.Page.SOLO), "confirm-key path selects and returns through the same generic page")
	menu.queue_free()
	await _frames(2)
	print("PICKER RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
