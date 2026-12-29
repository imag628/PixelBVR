extends SceneTree

## Option A regression: large search half-angle (180°) keeps true relative
## bearing; a target directly behind the nose is marked behind the aircraft,
## not compressed into the forward arc.

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("RADAR_LARGE ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run() -> void:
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
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var enemy := world.get_node("EnemyFighter") as Node2D
	var marks := world.get_node("RadarMarksWorld")
	var radar: Node = world.get_node("RadarSystem")
	player.set_physics_process(false)
	for n in ["EnemyFighter", "EnemyFighter2", "EnemyFighter3"]:
		(world.get_node(n) as Node2D).set_physics_process(false)
	player.global_position = Vector2(3000.0, 5000.0)
	player.rotation = 0.0  # forward = UP
	player.set("speed_kmh", 700.0)
	enemy.global_position = Vector2(3000.0, 5500.0)  # 5 km directly behind (down)
	enemy.rotation = PI  # forward = DOWN, moving along the line-radial 700 km/h
	enemy.set("speed_kmh", 700.0)
	(world.get_node("EnemyFighter2") as Node2D).global_position = Vector2(9000.0, 5000.0)
	(world.get_node("EnemyFighter3") as Node2D).global_position = Vector2(3000.0, 1000.0)
	player.get_node("Radar").set("search_half_angle_deg", 180.0)
	await _frames(135)
	var snapshots: Array = radar.call("get_snapshots")
	var snap: Dictionary = {}
	for s in snapshots:
		if s.get("target") == enemy:
			snap = s
			break
	_check(not snap.is_empty(), "180-degree search radar has an active snapshot of a target directly behind")
	if not snap.is_empty():
		var bearing := float(snap.get("bearing_rad", 0.0))
		_check(absf(absf(bearing) - PI) < 0.01, "behind target snapshot bearing is at ±180° true relative bearing")
		_check(absf(wrapf(float(marks.call("marker_radial", snap)) - bearing, -PI, PI)) < 0.001, "marker uses the true relative bearing without clamping to the old forward sector")
		var radial: Vector2 = Vector2.UP.rotated(float(marks.call("marker_radial", snap)))
		_check(radial.normalized().dot(Vector2.DOWN) > 0.99, "the level-1..3 icon for this target is physically behind the aircraft")
		_check(int(snap.get("level", 0)) >= 2, "the behind target still tracks normally under the 180-degree search cone")
	scene.queue_free()
	await _frames(2)
	GameConfig.radar_test_mode = false
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("RADAR_LARGE RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
