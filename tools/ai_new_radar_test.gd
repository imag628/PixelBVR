extends SceneTree

## AI new-radar regression (2026-12-29).
## Verifies the enemy AI owns a RadarSystem, uses levels 2 -> 4, fires missiles
## bound through that AI radar, and sees incoming level-4 locks as white warning.

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("AI_NEW_RADAR ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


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
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var enemy := world.get_node("EnemyFighter") as Node2D
	var ai: Node = enemy.get("ai_controller")
	var enemy_missiles: Node = world.get_node("EnemyMissileManager")
	var player_radar: Node = world.get_node("RadarSystem")
	var ai_radar: Node = ai.get("_new_radar")
	_check(ai_radar != null and ai_radar.is_inside_tree(), "enemy AI owns a live AI RadarSystem node")
	_check(world.get_node_or_null("AIRadarSystem_EnemyFighter") == ai_radar, "AI RadarSystem is mounted under World with a unique name")
	_check(not bool(ai_radar.get("accept_input")), "AI RadarSystem does not accept player Q/X input")
	_check(enemy_missiles.get("_new_radar") == ai_radar, "EnemyMissileManager is wired to the AI's new radar")
	# Deterministic 18 km setup: player above, facing away/down; enemy below faces up.
	player.set_physics_process(false)
	player.global_position = Vector2(3000.0, 3000.0)
	player.rotation = PI
	player.set("speed_kmh", 700.0)
	player.set("throttle_percent", 90.0)
	enemy.global_position = Vector2(3000.0, 4800.0)
	enemy.rotation = 0.0
	enemy.set("speed_kmh", 700.0)
	enemy.set("throttle_percent", 90.0)
	enemy.set("missile_count", 6)
	ai.set("_rng", RandomNumberGenerator.new())
	(ai.get("_rng") as RandomNumberGenerator).seed = 12345
	ai.set("_last_info_signature", "")
	var saw_tracked_before_lock := false
	var own_lock := false
	var saw_attack := false
	var launched_missile: Node2D = null
	for frame in range(1, 360):
		await physics_frame
		if ai_radar.call("get_fourth_target") == player:
			own_lock = true
		if bool(ai.get("_own_lock")):
			if str(ai.call("get_debug_snapshot").get("state", "")) == "MISSILE_ATTACK":
				saw_attack = true
		var alive_missiles: Array = enemy_missiles.call("get_alive_missiles")
		if not alive_missiles.is_empty():
			launched_missile = alive_missiles[0] as Node2D
			break
	_check(own_lock, "AI radar tracks the player and locks it as level 4 through the AI interface")
	_check(bool(ai.get("_own_lock")), "AI decision layer uses its new radar's fourth target as _own_lock")
	_check(saw_attack, "AI enters MISSILE_ATTACK when its new radar holds the level-4 target")
	_check(launched_missile != null, "AI launches a missile after its own new-radar lock")
	if launched_missile != null:
		_check(launched_missile.get("_tracker") == ai_radar, "AI missile datalink tracker is the AI's new RadarSystem")
		_check(launched_missile.get("_target") == player, "AI missile binds its fourth target (player)")
		_check(int(launched_missile.get("mode")) == 0, "AI missile starts in DATALINK mode from the new radar")

	# Player new radar level-4 lock on the AI must surface as AI white warning.
	var player_lock_ok := false
	if player_radar != null:
		for _i in range(90):
			if bool(player_radar.call("ai_lock_target", enemy)):
				player_lock_ok = true
				break
			await physics_frame
	await _frames(3)
	var white_warning := bool(ai.get("_white_warning"))
	_check(player_lock_ok and white_warning, "AI white warning is driven by the opponent's new-radar fourth lock (all-aspect)")

	scene.queue_free()
	await _frames(2)
	GameConfig.radar_test_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("AI_NEW_RADAR RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
