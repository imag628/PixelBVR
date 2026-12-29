extends SceneTree

## Regression for AI control-distance turn-away with temporary radar unlock:
## losing the radar lock while retreating must not switch the AI to SEARCH and
## must not abort the distance recovery early.

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("DISTANCE_KEEP ", "PASS" if condition else "FAIL ", message)


func _state_name(ai: Node) -> String:
	return str(ai.call("get_debug_snapshot").get("state", ""))


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	GameSettings.debug_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.ai_vs_ai_mode = false
	GameConfig.new_mechanics_classic_mode = true
	GameSettings.touch_mode = false
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_player_aircraft_official = false
	GameConfig.selected_ai_aircraft_official = false
	GameConfig.selected_ai_difficulty_index = 2  # FullSim: shorter reaction delay
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for _i in range(6):
		await physics_frame
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var enemy := world.get_node("EnemyFighter") as Node2D
	var ai: Node = enemy.get("ai_controller")
	var em: Node = world.get_node("EnemyMissileManager")
	(ai.get("_rng") as RandomNumberGenerator).seed = 12345
	ai.set("_last_info_signature", "")
	player.set_physics_process(false)
	player.global_position = Vector2(3000.0, 3000.0)
	player.rotation = PI
	player.set("speed_kmh", 700.0)
	player.set("throttle_percent", 90.0)
	enemy.global_position = Vector2(3000.0, 4000.0)  # 10 km, inside pref_low 12 km
	enemy.rotation = 0.0
	enemy.set("speed_kmh", 700.0)
	enemy.set("throttle_percent", 90.0)
	enemy.set("missile_count", 6)

	var control_seen := false
	var unlocked_while_control := false
	var unlocked_frames := 0
	var switch_to_search := false
	for _i in range(1, 1200):
		await physics_frame
		# Keep the launched missile(s) alive but frozen: the new AI goal is one
		# effective missile per target; frozen missiles keep counting without
		# hitting the player during this state test.
		for m in em.call("get_alive_missiles"):
			m.set_physics_process(false)
		var control := bool(ai.get("_control_distance_active"))
		var own_lock := bool(ai.get("_own_lock"))
		if control:
			control_seen = true
			if not own_lock:
				unlocked_while_control = true
				unlocked_frames += 1
				if _state_name(ai) != "MISSILE_ATTACK":
					switch_to_search = true
				if unlocked_frames >= 150:
					break
	_check(control_seen, "AI enters control-distance turn-away after reaching the per-target effective goal (1) inside pref_low")
	_check(unlocked_while_control, "radar lock naturally drops during the turn-away (target leaves the radar cone)")
	_check(unlocked_frames >= 150 and not switch_to_search, "after radar unlock the AI stays in MISSILE_ATTACK for at least 2.5 s while retreating")
	_check(bool(ai.get("_control_distance_active")), "control-distance retreat is not aborted by the temporary radar unlock")
	_check(_state_name(ai) == "MISSILE_ATTACK", "state remains MISSILE_ATTACK after radar unlock during retreat")

	# Shorten the distance thresholds so the retreat completes soon in test time.
	# (The real thresholds are 12/18 km; the logic is identical.)
	ai.set("pref_low_km", 0.5)
	ai.set("pref_high_km", 1.0)
	for _i in range(12):
		await physics_frame
		for m in em.call("get_alive_missiles"):
			m.set_physics_process(false)
	_check(not bool(ai.get("_control_distance_active")), "control-distance finishes once the upper distance bound is reached")
	_check(_state_name(ai) == "MISSILE_ATTACK", "after finishing the retreat and turning back, the AI remains in MISSILE_ATTACK instead of entering SEARCH")
	var locked_again := false
	for _i in range(1, 1200):
		await physics_frame
		for m in em.call("get_alive_missiles"):
			m.set_physics_process(false)
		if _state_name(ai) != "MISSILE_ATTACK":
			switch_to_search = true
		if bool(ai.get("_own_lock")):
			locked_again = true
			break
	_check(locked_again, "turn-back reacquires the target and AI locks it as level 4 again")
	_check(not switch_to_search and _state_name(ai) == "MISSILE_ATTACK", "reacquisition stays within MISSILE_ATTACK (no SEARCH fallback)")
	scene.queue_free()
	for _i in range(2):
		await physics_frame
	GameConfig.radar_test_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("DISTANCE_KEEP RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
