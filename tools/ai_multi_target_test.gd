extends SceneTree

## Multi-target AI slice regression (2026-12-29):
## nearest known enemy selection, target memory, and per-bound-target
## effective-missile counting.

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


class DummyTarget extends Node2D:
	var alive: bool = true
	var speed_kmh: float = 700.0
	var aircraft_id: String = "f35a_current"
	func get_velocity_vector_kmh() -> Vector2:
		return Vector2.UP.rotated(global_rotation) * speed_kmh
	func take_hit() -> void:
		alive = false


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("AI_MULTI ", "PASS" if condition else "FAIL ", message)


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
	GameConfig.selected_ai_difficulty_index = 2
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for _i in range(6):
		await physics_frame
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var enemy := world.get_node("EnemyFighter") as Node2D
	var ai: Node = enemy.get("ai_controller")
	var ai_radar: Node = ai.get("_new_radar")
	var em: Node = world.get_node("EnemyMissileManager")
	var dummy := DummyTarget.new()
	dummy.name = "DummyEnemy"
	world.add_child(dummy)
	dummy.global_position = Vector2(3000.0, 4300.0)  # 7 km from AI: nearer than player
	dummy.rotation = 0.0
	dummy.speed_kmh = 700.0
	player.set_physics_process(false)
	player.global_position = Vector2(3000.0, 3000.0)  # 20 km from AI
	player.rotation = PI
	player.set("speed_kmh", 700.0)
	player.set("throttle_percent", 90.0)
	enemy.global_position = Vector2(3000.0, 5000.0)
	enemy.rotation = 0.0
	enemy.set("speed_kmh", 700.0)
	enemy.set("throttle_percent", 90.0)
	enemy.set("missile_count", 6)
	(ai.get("_rng") as RandomNumberGenerator).seed = 12345
	ai.set("_last_info_signature", "")
	ai_radar.call("set_targets", [player, dummy])
	ai.set("_engaged_once", false)
	var focus_dummy := false
	var locked_dummy := false
	var fired_at_dummy := false
	var dummy_effective := 0
	var player_effective := -1
	for _i in range(1, 420):
		await physics_frame
		for m in em.call("get_alive_missiles"):
			m.set_physics_process(false)
		if bool(ai.get("_own_lock")) and ai.get("player") == dummy:
			focus_dummy = true
			locked_dummy = ai_radar.call("get_fourth_target") == dummy
			var alive_missiles: Array = em.call("get_alive_missiles")
			if not alive_missiles.is_empty():
				fired_at_dummy = alive_missiles[0].get("_target") == dummy
				break
	# Let the next 0.5 s approach evaluation register the new bound missile.
	for _i in range(40):
		await physics_frame
		for m in em.call("get_alive_missiles"):
			m.set_physics_process(false)
	dummy_effective = int(ai.call("_effective_missile_count_for", dummy))
	player_effective = int(ai.call("_effective_missile_count_for", player))
	_check(ai_radar.call("get_snapshots").size() >= 2, "AI radar tracks both the nearer dummy and the original opponent")
	_check(focus_dummy, "AI focuses the nearest tracked enemy (the dummy) rather than the farther original target")
	_check(locked_dummy, "AI locks its nearest tracked target as level 4")
	var memory: Dictionary = ai.get("_target_model_memory")
	_check(memory.has(int(dummy.get_instance_id())), "AI remembers the aircraft model once the dummy reaches level 2")
	_check(fired_at_dummy, "AI missile is bound to the nearest target dummy")
	_check(dummy_effective >= 1 and player_effective == 0, "effective missile count is attributed to the bound target only (dummy >= 1, original target 0)")
	scene.queue_free()
	for _i in range(2):
		await physics_frame
	GameConfig.radar_test_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("AI_MULTI RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
