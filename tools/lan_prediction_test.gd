extends SceneTree

## LAN client-side flight prediction regression on a real client scene with no
## sockets. A frozen host snapshot must not freeze the local player's input;
## large authority divergence snaps/predicted state, and host death wins.
## Run: godot --headless --fixed-fps 60 --path . --script tools/lan_prediction_test.gd

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("LAN_PREDICT ", "PASS " if condition else "FAIL ", message)


func _state(pos: Vector2, rot: float = 0.0) -> Dictionary:
	return {
		"position": pos, "rotation": rot, "speed_kmh": 700.0,
		"throttle_percent": 90.0, "afterburner": false, "current_g": 0.0,
		"alive": true, "radar_locked": false, "target_in_cone": false,
		"state": 0, "missile_count": 6, "max_missile_count": 6,
		"deep_stalled": false, "deep_stall_time_remaining": 0.0,
		"in_boundary_zone": false, "boundary_time_remaining": 0.0,
	}


func _snapshot(player_pos: Vector2, player_alive: bool = true, player_rot: float = 0.0) -> Dictionary:
	var client := _state(player_pos, player_rot)
	client["alive"] = player_alive
	return {
		"host": _state(Vector2(9000.0, 0.0)), "client": client,
		"missiles": [], "bullets": [], "chaff_clouds": [],
		"chaff_remaining": {}, "host_cannon": {}, "client_cannon": {},
	}


func _run() -> void:
	var watchdog := create_timer(20.0, true, false, true)
	watchdog.timeout.connect(func() -> void:
		print("LAN_PREDICT RESULT FAILURES: WATCHDOG TIMEOUT")
		quit(1)
	)
	GameSettings.load_settings_if_needed()
	GameSettings.debug_mode = false
	GameConfig.reload()
	GameConfig.five_v_five_mode = false
	var lan: Node = root.get_node("LanNetwork")
	lan.set("role", 2)
	lan.set("phase", 4)
	lan.set("match_seed", 20261231)
	lan.set("host_aircraft_id", "f35a_current")
	lan.set("client_aircraft_id", "f35a_current")
	lan.set("battle_snapshot", _snapshot(Vector2(1000.0, 0.0)))
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for _i in 4:
		await physics_frame
	var battle: Node = scene.get_node_or_null("LanBattle")
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	_check(battle != null, "LAN client mounts LanBattle")
	_check(battle != null and bool(player.get("network_prediction_enabled")) and bool(player.get("ai_controlled")) and player.is_physics_processing(), "client player runs prediction-mode flight physics")
	var frozen_pos := player.global_position
	Input.action_press("move_right")
	for _i in 10:
		await physics_frame
	Input.action_release("move_right")
	_check(absf(float(player.rotation)) > 0.005, "a frozen host snapshot does not freeze local steering: move_right turns the predicted plane immediately")
	_check(player.global_position.distance_to(frozen_pos) > 0.01, "predicted flight keeps moving between host snapshots")
	# Large positional divergence is snapped back to the host's authority.
	Input.action_release("move_right")
	var target_pos := Vector2(5000.0, 5000.0)
	lan.set("battle_snapshot", _snapshot(target_pos, true, 0.0))
	for _i in 3:
		await physics_frame
	_check(player.global_position.distance_to(target_pos) < 8.0, "large authoritative divergence snaps the predicted position back to the host snapshot")
	# Host death is authoritative and immediately disables local prediction.
	lan.set("battle_snapshot", _snapshot(target_pos, false, 0.0))
	for _i in 3:
		await physics_frame
	_check(not bool(player.get("alive")) and not player.is_physics_processing(), "host-authoritative death stops local prediction")
	scene.queue_free()
	for _i in 2:
		await physics_frame
	print("LAN_PREDICT RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
