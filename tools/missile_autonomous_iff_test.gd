extends SceneTree

## Missile autonomous-search IFF exception regression:
## - blind launch (STRAIGHT_SEARCH) ignores friend/foe and never acquires its launcher;
## - a friendly aircraft in the seeker envelope is acquired/tracked and can be
##   destroyed by that missile's proximity fuse;
## - losing radar datalink mid-course clears the old bound target, enters
##   INERTIAL_SEARCH and may then acquire a friendly aircraft;
## - normal radar locks still cannot target a friend (existing 5v5 suite).
## Run: godot --headless --fixed-fps 60 --path . --script tools/missile_autonomous_iff_test.gd

const WORLD := "BattleView/BattleViewport/World/"
const MODE_DATALINK := 0
const MODE_STRAIGHT_SEARCH := 1
const MODE_INERTIAL_SEARCH := 2
const MODE_ACTIVE_TRACK := 3
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("MISSILE_IFF ", "PASS " if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _new_scene(seed_value: int) -> Control:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	GameConfig.radar_test_mode = false
	GameConfig.ai_vs_ai_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameConfig.five_v_five_mode = true
	GameConfig.selected_player_aircraft_id = "f35a_current"
	GameConfig.selected_player_aircraft_official = true
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	scene.set("spawn_seed", seed_value)
	root.add_child(scene)
	await _frames(3)
	return scene


func _freeze_units(controller: Node) -> void:
	for raw in controller.get("_units"):
		(raw as Node2D).set_physics_process(false)


func _run() -> void:
	var watchdog := create_timer(30.0, true, false, true)
	watchdog.timeout.connect(func() -> void:
		print("MISSILE_IFF RESULT FAILURES: WATCHDOG TIMEOUT")
		quit(1)
	)
	# ---------------------------------------------------------------
	# A. Blind fire (no lock / no target) -> STRAIGHT_SEARCH.
	# ---------------------------------------------------------------
	var scene := await _new_scene(20261231)
	var controller: Node = scene.get_node("SquadBattleController")
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var blue: Array = controller.get("_blue")
	var blue2 := blue[1] as Node2D
	_freeze_units(controller)
	var player_radar: Node = scene.get_node(WORLD).get_node("SquadRadar_blue_1")
	var manager: Node = world.get_node("MissileManager")
	_check(player_radar.call("get_fourth_target") == null, "A: no fourth target before blind launch")
	var fired: bool = bool(manager.call("try_fire_ai"))
	_check(fired, "A: player blind-fires a missile")
	var missile: Node2D = manager.call("get_alive_missiles")[0] if manager.call("get_alive_missiles").size() > 0 else null
	_check(missile != null, "A: blind-fired missile exists")
	if missile != null:
		_check(int(missile.get("mode")) == MODE_STRAIGHT_SEARCH and missile.get("_target") == null, "A: no fourth target starts in STRAIGHT_SEARCH with no bound target")
		await _frames(2)
		_check(missile.get("_target") == null, "A: autonomous seeker never acquires its own launcher")
		_check(missile.get("_target") != player, "A: launcher is excluded from autonomous candidates")
		# A friendly aircraft enters the search envelope: no IFF in this mode.
		var forward := Vector2.UP.rotated(missile.global_rotation)
		blue2.global_position = missile.global_position + forward * 500.0  # 5 km directly ahead
		await _frames(3)
		_check(missile.get("_target") == blue2, "A: a friendly aircraft in the seeker envelope is acquired")
		_check(int(missile.get("mode")) == MODE_ACTIVE_TRACK and bool(missile.get("_autonomous_target")), "A: friendly acquisition moves to ACTIVE_TRACK with autonomous-target flag")
		# Bring the acquired friendly into the fuse radius: the autonomous target
		# is treated as valid and is destroyed by this missile.
		var blue_before := int(controller.call("get_team_alive_counts")["blue"])
		blue2.global_position = missile.global_position + Vector2.UP.rotated(missile.global_rotation) * 10.0
		await _frames(4)
		_check(not bool(blue2.get("alive")) and int(controller.call("get_team_alive_counts")["blue"]) == blue_before - 1, "A: proximity fuse destroys the autonomously acquired friendly target")
		_check(str(blue2.get("last_killer_unit_id")) == "blue_1", "A: the autonomous friendly-fire kill is credited to the launching aircraft")
	scene.queue_free()
	await _frames(2)

	# ---------------------------------------------------------------
	# B. Datalink lost after launch -> INERTIAL_SEARCH -> friendly acquisition.
	# ---------------------------------------------------------------
	scene = await _new_scene(20261232)
	controller = scene.get_node("SquadBattleController")
	world = scene.get_node(WORLD)
	player = world.get_node("PlayerFighter") as Node2D
	blue = controller.get("_blue")
	var red: Array = controller.get("_red")
	blue2 = blue[1] as Node2D
	var red3 := red[2] as Node2D
	_freeze_units(controller)
	player_radar = world.get_node("SquadRadar_blue_1")
	manager = world.get_node("MissileManager")
	# Make a deterministic forward geometry: player shoots +X, red3 is 30 km
	# directly ahead and moving back toward the player (trackable at range).
	player.rotation = PI * 0.5
	red3.global_position = player.global_position + Vector2.RIGHT * 3000.0
	red3.rotation = -PI * 0.5
	red3.set("speed_kmh", 1500.0)
	await _frames(2)
	var tracked_ok := false
	for _i in range(220):
		await _frames(1)
		if int(player_radar.call("get_target_level", red3)) >= 2:
			tracked_ok = true
			break
	_check(tracked_ok, "B: red3 at 30 km becomes radar-tracked")
	var locked: bool = bool(player_radar.call("ai_lock_target", red3))
	_check(locked and player_radar.call("get_fourth_target") == red3, "B: radar level-4 lock on red3")
	var fired_locked: bool = bool(manager.call("try_fire_ai"))
	_check(fired_locked, "B: missile launches on the radar fourth target")
	var locked_missile: Node2D = manager.call("get_alive_missiles")[0] if manager.call("get_alive_missiles").size() > 0 else null
	_check(locked_missile != null and locked_missile.get("_target") == red3 and int(locked_missile.get("mode")) == MODE_DATALINK, "B: launch starts bound to red3 in DATALINK")
	if locked_missile != null:
		# Rotate the launcher radar away. Radar loses track -> missile loses datalink.
		player.rotation = -PI * 0.5
		var inertial_ok := false
		for _i in range(260):
			await _frames(1)
			if int(locked_missile.get("mode")) == MODE_INERTIAL_SEARCH:
				inertial_ok = true
				break
		_check(inertial_ok, "B: datalink loss moves the missile to INERTIAL_SEARCH")
		_check(locked_missile.get("_target") == null and not bool(locked_missile.get("_autonomous_target")), "B: entering inertial search clears the old bound target and resets autonomous flag")
		# A friendly aircraft enters the missile's own search envelope.
		var forward := Vector2.UP.rotated(locked_missile.global_rotation)
		blue2.global_position = locked_missile.global_position + forward * 500.0
		await _frames(4)
		_check(int(locked_missile.get("mode")) == MODE_ACTIVE_TRACK and locked_missile.get("_target") == blue2, "B: after datalink loss the autonomous seeker acquires a friendly aircraft")
		_check(bool(locked_missile.get("_autonomous_target")), "B: inertial-search friendly acquisition carries the autonomous-target flag")
		# The normal radar target list still contains only red: the exception
		# happened only inside the missile seeker.
		var radar_targets: Array = player_radar.call("get_seeker_targets")
		var radar_only_enemy := true
		for t in radar_targets:
			if str(t.get("team_id")) != "red":
				radar_only_enemy = false
		_check(radar_only_enemy, "B: player radar target list remains enemy-only after the missile exception")
	scene.queue_free()
	await _frames(2)
	print("MISSILE_IFF RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
