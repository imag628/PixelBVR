extends SceneTree

## Multi-target AI side-fly plan regression (2026-12-29):
## nearest 4 tracked targets at most; longest distance prefix that fits;
## 5-degree cone margin; bisector lateral offset capped at 90 degrees.

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("SIDE_FLY_PLAN ", "PASS" if condition else "FAIL ", message)


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	GameSettings.debug_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.ai_vs_ai_mode = false
	GameSettings.touch_mode = false
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_player_aircraft_official = false
	GameConfig.selected_ai_aircraft_official = false
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for _i in range(5):
		await physics_frame
	var world := scene.get_node(WORLD)
	var enemy := world.get_node("EnemyFighter") as Node2D
	var ai: Node = enemy.get("ai_controller")
	var origin := enemy.global_position
	var km_px := GameUnits.PIXELS_PER_KM

	# Helper: snapshots by (distance_km, angle_deg, level, ghost).
	var cases := [
		# 5 targets; third nearest is 170° away -> cannot join 0/10° prefix.
		[[1.0, 0.0, 2, false], [2.0, 10.0, 2, false], [3.0, 170.0, 2, false], [4.0, 5.0, 2, false], [5.0, 15.0, 2, false]],
		# 5 close targets: only nearest 4 may be used, plus a nearer level-1 and ghost must be ignored.
		[[0.5, 7.0, 1, false], [0.6, 8.0, 2, true], [1.0, 0.0, 2, false], [2.0, 1.0, 2, false], [3.0, 2.0, 2, false], [4.0, 3.0, 2, false], [5.0, 4.0, 2, false]],
	]
	var snapshots_a: Array = []
	for row in cases[0]:
		var angle := deg_to_rad(float(row[1]))
		snapshots_a.append({"ghost": bool(row[3]), "level": int(row[2]), "position": origin + Vector2(cos(angle), sin(angle)) * float(row[0]) * km_px, "target": null})
	var plan_a: Dictionary = ai.call("compute_side_fly_plan", snapshots_a, 60.0)
	_check(bool(plan_a.get("valid", false)) and int(plan_a.get("count", 0)) == 2, "failing third-nearest target stops prefix at the first two (no skipping to a farther target)")
	_check(absf(float(plan_a.get("width_deg", 0.0)) - 10.0) < 0.01, "minimal covering arc width for two targets at 0° and 10° is 10°")
	_check(absf(float(plan_a.get("offset_deg", 0.0)) - 50.0) < 0.01, "offset for half-angle 60°/width 10° uses half-angle - 5° - width/2 = 50°")

	var snapshots_b: Array = []
	for row in cases[1]:
		var angle := deg_to_rad(float(row[1]))
		snapshots_b.append({"ghost": bool(row[3]), "level": int(row[2]), "position": origin + Vector2(cos(angle), sin(angle)) * float(row[0]) * km_px, "target": null})
	var plan_b: Dictionary = ai.call("compute_side_fly_plan", snapshots_b, 180.0)
	_check(bool(plan_b.get("valid", false)) and int(plan_b.get("count", 0)) == 4, "at most the nearest 4 level>=2 active targets are used for side-fly (5th is ignored)")
	_check(absf(float(plan_b.get("width_deg", 0.0)) - 3.0) < 0.01, "the 4 selected targets cover 0°..3° (10° level-2 target at 0.6 km is a GHOST and ignored)")
	_check(absf(float(plan_b.get("offset_deg", 0.0)) - 90.0) < 0.01, "when the cone is wide, bisector offset is capped at 90°")
	_check(not (plan_b.get("targets", []) as Array).is_empty() and (plan_b.get("targets", []) as Array).size() == 4, "plan reports exactly 4 kept targets")
	scene.queue_free()
	for _i in range(2):
		await physics_frame
	GameConfig.radar_test_mode = false
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("SIDE_FLY_PLAN RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
