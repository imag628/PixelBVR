extends SceneTree

## Deterministic AI smoke tests. Run:
## godot --headless --fixed-fps 60 --path <project> --script tools/ai_smoke_test.gd
## Covers formal spawn/loadout, precompute outputs, missile attack, terminal
## gunfight + Plan A + heat latch, and safety/boundary not killing the AI.

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _new_scene() -> Control:
	# This is the legacy single-target AI regression; keep it on the explicit
	# rollback path now that formal Classic 1v1 defaults to the new radar/AI.
	GameConfig.new_mechanics_classic_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.ai_vs_ai_mode = false
	GameConfig.five_v_five_mode = false
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for i in range(3):
		await physics_frame
	return scene


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("AI_SMOKE ", "PASS" if condition else "FAIL", " ", message)


func _run() -> void:
	# 1. Formal spawn/loadout and precompute.
	var s := await _new_scene()
	var player: Node2D = s.get_node(WORLD + "PlayerFighter")
	var enemy: Node2D = s.get_node(WORLD + "EnemyFighter")
	var ai = enemy.ai_controller
	var ppos: Vector2 = player.global_position
	var epos: Vector2 = enemy.global_position
	_check(absf(ppos.x - 1000.0) < 4.0 and ppos.y >= 795.0 and ppos.y <= 9205.0, "player spawns on x=10km safe vertical line")
	_check(absf(epos.x - 9000.0) < 4.0 and epos.y >= 795.0 and epos.y <= 9205.0, "enemy spawns on symmetric x=90km safe vertical line")
	_check(absf(ppos.y - epos.y) <= 5003.0, "vertical separation at spawn <= 50km")
	var p_face := Vector2.UP.rotated(s._rotation_facing_center(ppos))
	var e_face := Vector2.UP.rotated(s._rotation_facing_center(epos))
	_check(p_face.dot((GameUnits.MAP_CENTER - ppos).normalized()) > 0.9999, "player spawn heading faces map centre")
	_check(e_face.dot((GameUnits.MAP_CENTER - epos).normalized()) > 0.9999, "enemy spawn heading faces map centre")
	_check(player.missile_count == 6 and enemy.missile_count == 6, "both start with 6 missiles")
	_check(int(s.get_node(WORLD + "CannonManager").ammo) == 100 and int(s.get_node(WORLD + "EnemyCannonManager").ammo) == 100, "both cannons start with 100 rounds")
	var ac := GameConfig.get_aircraft("f35a_current")
	var ms := GameConfig.get_missile("aim_120d")
	var pref := AIMath.compute_preferred_range(ac, ms)
	_check(absf(float(pref["a"]) - 12.0) < 0.001, "preferred a = seeker 12 km")
	_check(float(pref["b"]) > 17.9 and float(pref["b"]) < 18.0, "preferred b ~17.96 km at 1000km/h")
	var ref := AIMath.get_escape_reference("f35a_current", "aim_120d", "f35a_current", 2.0)
	_check(float(ref["D_escape_km"]) > 1.0 and float(ref["T_safe_seconds"]) > 1.0, "escape reference computed positive")
	s.queue_free()
	await process_frame

	# 2. Missile attack: lock at 18 km -> delayed MISSILE_ATTACK -> two launches -> standoff/control.
	var s2 := await _new_scene()
	player = s2.get_node(WORLD + "PlayerFighter")
	enemy = s2.get_node(WORLD + "EnemyFighter")
	ai = enemy.ai_controller
	var em: Node = s2.get_node(WORLD + "EnemyMissileManager")
	player.global_position = Vector2(3000, 3000)
	player.rotation = PI
	player.speed_kmh = 700.0
	player.throttle_percent = 90.0
	enemy.global_position = Vector2(3000, 4800)
	enemy.rotation = 0.0
	enemy.speed_kmh = 700.0
	enemy.throttle_percent = 90.0
	enemy.missile_count = 6
	ai._rng.seed = 12345
	ai._last_info_signature = ""
	var saw_attack := false
	var min_ammo := 6
	for i in range(1, 300):
		await physics_frame
		var d: Dictionary = ai.get_debug_snapshot()
		if d["state"] == "MISSILE_ATTACK":
			saw_attack = true
		min_ammo = mini(min_ammo, int(enemy.missile_count))
		if min_ammo <= 4:
			break
	_check(saw_attack, "lock transitions to MISSILE_ATTACK")
	_check(min_ammo <= 4, "launches a second missile while effective count < 2")
	_check(int(em.get_debug_lock_metrics().get("has_launch", false)), "enemy missile launch recorded")
	s2.queue_free()
	await process_frame

	# 3. Gunfight with zero missiles: immediate terminal DOGFIGHT, cannon priority/fire and heat stop.
	var s3 := await _new_scene()
	player = s3.get_node(WORLD + "PlayerFighter")
	enemy = s3.get_node(WORLD + "EnemyFighter")
	var ec: Node = s3.get_node(WORLD + "EnemyCannonManager")
	ai = enemy.ai_controller
	player.set_physics_process(false)
	player.global_position = Vector2(3000, 4800)
	player.speed_kmh = 0.0
	enemy.global_position = Vector2(3000, 5000)
	enemy.rotation = 0.0
	enemy.speed_kmh = 700.0
	enemy.throttle_percent = 90.0
	enemy.afterburner = false
	enemy.missile_count = 0
	ai._rng.seed = 12345
	ai._last_info_signature = ""
	var entered_gunfight := false
	var heat_stop_seen := false
	var max_heat := 0.0
	for i in range(1, 260):
		await physics_frame
		var d: Dictionary = ai.get_debug_snapshot()
		if d["state"] == "DOGFIGHT":
			entered_gunfight = true
		if not bool(d["gun_heat_allowed"]):
			heat_stop_seen = true
		max_heat = maxf(max_heat, float(ec.get_heat_fraction()))
		if heat_stop_seen:
			break
	_check(entered_gunfight, "3km visual contact enters terminal DOGFIGHT immediately")
	_check(int(ec.get_ammo()) < 100, "gunfight fires the cannon with zero missiles")
	_check(heat_stop_seen and max_heat <= 0.90, "cannon stops by heat rule before exceeding 90%")
	s3.queue_free()
	await process_frame

	# 4. Safety lookahead: turning toward the boundary at 700 km/h turns back and survives.
	var s4 := await _new_scene()
	player = s4.get_node(WORLD + "PlayerFighter")
	enemy = s4.get_node(WORLD + "EnemyFighter")
	ai = enemy.ai_controller
	player.set_physics_process(false)
	player.global_position = Vector2(5000, 5000)
	enemy.global_position = Vector2(700, 5000)
	enemy.rotation = -PI / 2.0
	enemy.speed_kmh = 700.0
	enemy.throttle_percent = 90.0
	enemy.afterburner = false
	ai._rng.seed = 123
	ai._last_info_signature = ""
	for i in range(360):
		await physics_frame
	_check(bool(enemy.alive) and not bool(enemy.in_boundary_zone), "boundary safety turns back before entering the penalty band")
	s4.queue_free()
	await process_frame

	print("AI_SMOKE RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
