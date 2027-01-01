extends SceneTree

## LAN client smoothness regression: interpolation helpers for fighter/missile
## snapshots and time-based tracer extrapolation. No sockets or live peers.
## Run: godot --headless --fixed-fps 60 --path . --script tools/lan_interpolation_test.gd

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("LAN_INTERP ", "PASS " if condition else "FAIL ", message)


func _run() -> void:
	var battle_script = load("res://scripts/lan_battle.gd")
	var battle: Node = battle_script.new()
	_check(absf(battle.INPUT_INTERVAL - 1.0 / 60.0) < 0.00001 and absf(battle.CLIENT_SNAPSHOT_INTERVAL - 1.0 / 30.0) < 0.00001, "client inputs are sent at 60Hz while host snapshots remain 30Hz")
	# Fighter midpoint and interpolation of smooth telemetry.
	var prev := {
		"position": Vector2(0.0, 0.0), "rotation": 0.0, "speed_kmh": 100.0,
		"throttle_percent": 80.0, "current_g": 1.0, "alive": true,
		"state": 2, "radar_locked": false, "missile_count": 4,
	}
	var curr := {
		"position": Vector2(100.0, 200.0), "rotation": PI * 0.5, "speed_kmh": 200.0,
		"throttle_percent": 100.0, "current_g": 3.0, "alive": true,
		"state": 4, "radar_locked": true, "missile_count": 3,
	}
	var mid: Dictionary = battle.call("_interpolate_fighter_state", prev, curr, 0.5)
	_check((mid["position"] as Vector2).distance_to(Vector2(50.0, 100.0)) < 0.001 and absf(float(mid["rotation"]) - PI * 0.25) < 0.001, "fighter position and rotation interpolate at half alpha")
	_check(absf(float(mid["speed_kmh"]) - 150.0) < 0.001 and absf(float(mid["throttle_percent"]) - 90.0) < 0.001 and absf(float(mid["current_g"]) - 2.0) < 0.001, "speed, throttle and G are interpolated for smooth HUD readouts")
	_check(int(mid["state"]) == 4 and bool(mid["radar_locked"]) and int(mid["missile_count"]) == 3, "discrete authoritative fighter fields use the current snapshot")
	# Shortest-path rotation across -PI/PI.
	var wrapped_prev := {"position": Vector2.ZERO, "rotation": 3.0, "alive": true}
	var wrapped_curr := {"position": Vector2.ZERO, "rotation": -3.0, "alive": true}
	var wrapped_mid: Dictionary = battle.call("_interpolate_fighter_state", wrapped_prev, wrapped_curr, 0.5)
	_check(absf(absf(wrapf(float(wrapped_mid["rotation"]), -PI, PI)) - PI) < 0.01, "rotation interpolation takes the shortest path across the pi seam")
	# Dead aircraft is never interpolated or kept alive.
	var dead := curr.duplicate()
	dead["alive"] = false
	dead["position"] = Vector2(500.0, 0.0)
	var dead_mid: Dictionary = battle.call("_interpolate_fighter_state", prev, dead, 0.5)
	_check(not bool(dead_mid["alive"]) and (dead_mid["position"] as Vector2).is_equal_approx(Vector2(500.0, 0.0)), "death snaps to the authoritative current snapshot")

	# Missiles are paired by instance id; newly spawned ones stay at current pos.
	var prev_missiles := [
		{"id": 1, "owner": "host", "position": Vector2(0.0, 0.0), "rotation": 0.0},
		{"id": 2, "owner": "client", "position": Vector2(100.0, 0.0), "rotation": 0.0},
	]
	var curr_missiles := [
		{"id": 1, "owner": "host", "position": Vector2(60.0, 0.0), "rotation": 0.5},
		{"id": 3, "owner": "host", "position": Vector2(10.0, 20.0), "rotation": 1.0},
	]
	var miss_mid: Array = battle.call("_interpolate_missiles", prev_missiles, curr_missiles, 0.5)
	_check(miss_mid.size() == 2, "missile interpolation keeps only current authoritative missiles")
	_check(int(miss_mid[0]["id"]) == 1 and (miss_mid[0]["position"] as Vector2).distance_to(Vector2(30.0, 0.0)) < 0.001 and absf(float(miss_mid[0]["rotation"]) - 0.25) < 0.001, "existing missiles interpolate their position and rotation")
	_check(int(miss_mid[1]["id"]) == 3 and (miss_mid[1]["position"] as Vector2).distance_to(Vector2(10.0, 20.0)) < 0.001, "newly spawned missiles start at the current snapshot position")
	# Old missile 2 disappears immediately at the newest snapshot.
	_check(not miss_mid.any(func(m: Dictionary) -> bool: return int(m.get("id", 0)) == 2), "expired missile proxies are not carried through interpolation")

	# Bullets extrapolate along their snapshot velocity at 60Hz and cap at 80 ms.
	var effects: Node2D = load("res://scripts/lan_client_effects.gd").new()
	effects.call("set_bullets", [{"position": Vector2(10.0, 0.0), "velocity": Vector2(100.0, 0.0)}])
	var t0 := int(effects.get("_snapshot_msec"))
	var points: Array = effects.call("get_bullet_positions", t0 + 50)
	_check(points.size() == 1 and (points[0] as Vector2).distance_to(Vector2(15.0, 0.0)) < 0.001, "tracer heads advance by snapshot velocity between host snapshots")
	points = effects.call("get_bullet_positions", t0 + 1000)
	_check(points.size() == 1 and (points[0] as Vector2).distance_to(Vector2(18.0, 0.0)) < 0.001, "tracer extrapolation is capped at 80 ms during packet loss")
	effects.free()
	battle.free()
	print("LAN_INTERP RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
