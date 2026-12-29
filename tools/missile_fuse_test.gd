extends SceneTree

## Full-range proximity fuse regression (2026-12-29):
## every aircraft inside the fuse is destroyed together, including non-bound
## aircraft and the launcher after the missile has flown clear once.

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("MISSILE_FUSE ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _new_scene() -> Control:
	GameSettings.load_settings_if_needed()
	GameSettings.debug_mode = true
	GameConfig.radar_test_mode = true
	GameConfig.ai_vs_ai_mode = false
	GameSettings.touch_mode = false
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_player_aircraft_official = false
	GameConfig.selected_ai_aircraft_official = false
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(5)
	return scene


func _new_missile(world: Node, launcher: Node2D, target: Node2D, at: Vector2, speed: float) -> Node2D:
	var missile: Node2D = (load("res://scripts/missile.gd") as GDScript).new()
	world.add_child(missile)
	missile.call("apply_config", GameConfig.get_official_missile("aim_120d"))
	missile.call("setup", launcher, null, target, null, 25.0, null)
	missile.global_position = at
	missile.set("speed_kmh", speed)
	missile.set("rotation", 0.0)
	return missile


func _run() -> void:
	# A. Bound target + a non-bound target inside the fuse both die; an aircraft
	# outside the fuse survives; the missile ends immediately.
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	var scene := await _new_scene()
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var e1 := world.get_node("EnemyFighter") as Node2D
	var e2 := world.get_node("EnemyFighter2") as Node2D
	var e3 := world.get_node("EnemyFighter3") as Node2D
	for node in [player, e1, e2, e3]:
		node.set_physics_process(false)
	player.global_position = Vector2(2000.0, 5000.0)
	e1.global_position = Vector2(6000.0, 5000.0)
	e2.global_position = Vector2(6005.0, 5000.0)  # also inside 0.2 km (20 world px) fuse
	e3.global_position = Vector2(6060.0, 5000.0)  # 0.6 km away, outside the fuse
	var m1 := _new_missile(world, player, e1, Vector2(6000.0, 5000.0), 720.0)
	await _frames(2)
	_check(m1 != null and not bool(m1.get("alive")), "missile detonates and ends on the full-range fuse")
	_check(not bool(e1.get("alive")), "the bound target inside the fuse is destroyed")
	_check(not bool(e2.get("alive")), "a non-bound aircraft inside the same fuse is destroyed in the same blast")
	_check(bool(e3.get("alive")), "an aircraft outside the fuse survives")
	_check(bool(player.get("alive")), "a launcher far outside the fuse survives this blast")
	scene.queue_free()
	await _frames(2)

	# B. Launch safety and later self-damage: a freshly launched missile does
	# not explode on its own launcher while clearing the fuse; after it has
	# flown clear, returning into the launcher's fuse kills the launcher.
	var scene_b := await _new_scene()
	var world_b := scene_b.get_node(WORLD)
	var player_b := world_b.get_node("PlayerFighter") as Node2D
	player_b.set_physics_process(false)
	player_b.global_position = Vector2(2000.0, 5000.0)
	player_b.set("speed_kmh", 700.0)
	var m2 := _new_missile(world_b, player_b, null, player_b.global_position + Vector2(300.0, 0.0), 1000.0)
	await _frames(2)
	_check(bool(m2.get("alive")) and bool(player_b.get("alive")), "missile flying clear of its launcher is armed without self-destructing at launch")
	_check(bool(m2.get("_launcher_fuse_armed")), "launcher fuse is armed after the missile clears the fuse radius")
	m2.global_position = player_b.global_position - Vector2(5.0, 0.0)
	m2.set("speed_kmh", 0.0)
	await _frames(2)
	_check(not bool(player_b.get("alive")), "launcher is destroyed after its own armed missile re-enters the fuse radius")
	_check(not bool(m2.get("alive")), "the self-damaging missile also ends immediately")
	scene_b.queue_free()
	await _frames(2)

	# C. Normal launch through MissileManager does not instantly explode.
	var scene_c := await _new_scene()
	var world_c := scene_c.get_node(WORLD)
	var player_c := world_c.get_node("PlayerFighter") as Node2D
	var manager: Node = world_c.get_node("MissileManager")
	_check(bool(manager.call("_try_fire")), "normal MissileManager launch accepted for launch-safety check")
	var m3: Node2D = manager.get("_last_missile") as Node2D
	await _frames(30)
	_check(m3 != null and is_instance_valid(m3) and bool(m3.get("alive")) and bool(player_c.get("alive")), "a normal player launch survives the first 0.5 s without self-destructing")
	scene_c.queue_free()
	await _frames(2)

	GameConfig.radar_test_mode = false
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("MISSILE_FUSE RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
