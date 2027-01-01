extends SceneTree

## SOLO page -> 5 VS 5 -> START integration regression.
## Run: godot --headless --fixed-fps 60 --path . --script tools/five_v_five_menu_test.gd

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("5V5_MENU ", "PASS " if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _click(position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = position
	_menu.call("_gui_input", event)


var _menu: Control


func _run() -> void:
	var watchdog := create_timer(20.0, true, false, true)
	watchdog.timeout.connect(func() -> void:
		print("5V5_MENU RESULT FAILURES: WATCHDOG TIMEOUT")
		quit(1)
	)
	GameSettings.load_settings_if_needed()
	GameSettings.debug_mode = false
	GameConfig.reload()
	GameConfig.five_v_five_mode = false
	GameConfig.selected_player_aircraft_id = "f35a_current"
	GameConfig.selected_player_aircraft_official = true
	GameSettings.set_last_classic_1v1_difficulty(1)
	var classic_difficulty_before := int(GameSettings.last_classic_1v1_difficulty_index)
	_menu = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(_menu)
	current_scene = _menu
	await _frames(3)
	_menu.call("_enter_solo")
	await _frames(1)
	_check(str(_menu.get("_solo_mode")) == "1v1", "Solo opens with 1V1 selected; existing default preserved")
	_check(GameConfig.five_v_five_mode == false, "entering Solo does not enable 5v5")
	# Click the visible 5 VS 5 row (was NvN).
	var five_rect: Rect2 = _menu.call("_solo_mode_rect", "5v5")
	var one_rect: Rect2 = _menu.call("_solo_mode_rect", "1v1")
	var pvp_rect: Rect2 = _menu.call("_solo_pvp_rect")
	_check(five_rect.position.y > one_rect.position.y and five_rect.end.y <= pvp_rect.position.y and pvp_rect.position.y > five_rect.position.y, "5v5 now sits directly under 1V1 and PVP moved below it")
	_click(five_rect.get_center())
	_check(str(_menu.get("_solo_mode")) == "5v5", "clicking the 5v5 row selects the replacement NvN mode")
	# Click back to 1V1 and then 5v5 again to prove both are selectable.
	_click(one_rect.get_center())
	_check(str(_menu.get("_solo_mode")) == "1v1", "1V1 remains selectable alongside 5v5")
	_click(five_rect.get_center())
	_check(str(_menu.get("_solo_mode")) == "5v5", "5v5 can be selected again")
	# Start via the actual START rectangle.
	var start_rect: Rect2 = _menu.call("_solo_start_rect")
	_click(start_rect.get_center())
	_check(GameConfig.five_v_five_mode, "START on the 5v5 config sets the formal 5v5 flag")
	_check(GameConfig.ai_vs_ai_mode == false and GameConfig.radar_test_mode == false and GameConfig.new_mechanics_classic_mode == false, "START clears the other special modes")
	_check(int(GameSettings.last_classic_1v1_difficulty_index) == classic_difficulty_before, "starting 5v5 does not overwrite the remembered 1v1 difficulty")
	# Wait for the deferred scene change and verify the squad battle controller.
	var battle: Node = null
	for _i in range(120):
		await process_frame
		if current_scene != null and is_instance_valid(current_scene) and current_scene.get_node_or_null("SquadBattleController") != null:
			battle = current_scene
			break
	_check(battle != null, "START enters the real battle scene with SquadBattleController")
	if battle != null:
		_check(battle.get_node_or_null("SquadHud") != null and battle.get_node_or_null("SquadResultOverlay") != null, "the entered battle has the 5v5 HUD and result overlay")
		var controller: Node = battle.get_node("SquadBattleController")
		var counts: Dictionary = controller.call("get_team_alive_counts")
		_check(int(counts["blue"]) == 5 and int(counts["red"]) == 5, "the battle entered from the menu has five blue and five red units")
		var world := battle.get_node("BattleView/BattleViewport/World")
		_check(world.get_node("PlayerFighter").get("team_id") == "blue" and world.get_node("EnemyFighter").get("team_id") == "red", "player/enemy base nodes are BLUE 1 / RED 1 in the entered match")
	print("5V5_MENU RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
