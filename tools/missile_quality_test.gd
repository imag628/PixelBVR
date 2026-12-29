extends SceneTree

## Regression for the removed missile lock-quality C/capability parameter.
## Run: godot --headless --fixed-fps 60 --path <project> --script tools/missile_quality_test.gd

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("MISSILE_QUALITY ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	# 1. Every runtime missile copy has the field gone, while the other quality
	#    parameters and direct endpoints are preserved.
	var local_missile: Dictionary = GameConfig.get_missile("aim_120d")
	var official_missile: Dictionary = GameConfig.get_official_missile("aim_120d")
	for label in ["local", "official"]:
		var missile_cfg: Dictionary = local_missile if label == "local" else official_missile
		var lock_quality: Dictionary = missile_cfg.get("lock_quality", {})
		_check(not lock_quality.has("capability"), "%s missile JSON no longer has lock_quality.capability" % label)
		_check(absf(float(lock_quality.get("quality_roll_min", 0.0)) - 0.8) < 0.0001 and absf(float(lock_quality.get("quality_roll_max", 0.0)) - 1.2) < 0.0001, "%s missile keeps q range 0.8..1.2" % label)
		_check(absf(float(lock_quality.get("required_dv_min_kmh", 0.0)) - 20.0) < 0.0001 and absf(float(lock_quality.get("required_dv_max_kmh", 0.0)) - 300.0) < 0.0001, "%s missile keeps direct required-dv endpoints 20..300" % label)
	var build_cfg_path := ProjectSettings.globalize_path("res://builds/windows/config/missiles.json")
	var build_file := FileAccess.open(build_cfg_path, FileAccess.READ)
	_check(build_file != null, "builds/windows/config/missiles.json is readable")
	if build_file != null:
		_check(not build_file.get_as_text().contains("\"capability\""), "builds/windows/config copy also has capability removed")

	# 2. ConfigEditor no longer offers the field and its endpoint descriptions
	#    no longer mention C=100.
	var entries: Array = ConfigEditor.build_entries(1, official_missile)
	var paths: Array[String] = []
	var descriptions := {}
	for entry in entries:
		paths.append(str(entry.get("path", "")))
		descriptions[str(entry.get("path", ""))] = str(entry.get("desc", ""))
	_check(not paths.has("lock_quality.capability"), "ConfigEditor no longer lists lock_quality.capability")
	_check(paths.has("lock_quality.quality_roll_min") and paths.has("lock_quality.quality_roll_max"), "ConfigEditor still lists both q range fields")
	_check(paths.has("lock_quality.required_dv_min_kmh") and paths.has("lock_quality.required_dv_max_kmh"), "ConfigEditor still lists both required-dv endpoint fields")
	_check(not str(descriptions.get("lock_quality.required_dv_min_kmh", "")).contains("C=100") and not str(descriptions.get("lock_quality.required_dv_max_kmh", "")).contains("C=100"), "ConfigEditor endpoint descriptions no longer mention C=100")
	_check(not ConfigEditor.MISSILE_META.has("lock_quality.capability"), "ConfigEditor MISSILE_META has no capability entry")

	# 3. Runtime lock-quality math: required_dv = curve / (q * chaff_factor).
	#    C=100 == q=1 before removal, so q=1 thresholds must stay identical.
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	var player := scene.get_node(WORLD + "PlayerFighter") as Node2D
	var enemy := scene.get_node(WORLD + "EnemyFighter") as Node2D
	player.set_physics_process(false)
	enemy.set_physics_process(false)
	player.global_position = Vector2(2000.0, 5000.0)
	player.rotation = PI * 0.5
	enemy.global_position = Vector2(2000.0, 4000.0)  # 10 km above the player, straight up
	enemy.rotation = 0.0
	enemy.speed_kmh = 200.0
	var missile: Node2D = load("res://scripts/missile.gd").new()
	scene.add_child(missile)
	missile.call("apply_config", official_missile)
	missile.global_position = player.global_position
	missile.set("_target", enemy)
	missile.set("_chaff_field", null)
	_check(missile.get("lock_capability") == null, "missile has no lock_capability property/field")
	var expected_at_q1 := 20.0 + 280.0 * pow(9.0 / 11.0, 3.0)  # 10 km on the 1..12 km cubic curve
	var required_by_q := {}
	for q in [1.0, 0.8, 1.2]:
		var qv := float(q)
		missile.set("quality_roll", qv)
		missile.call("_refresh_lock_quality")
		var metrics: Dictionary = missile.call("get_lock_quality_metrics")
		_check(bool(metrics.get("valid", false)), "lock quality is valid at 10 km with q=%.1f" % qv)
		_check(not metrics.has("capability"), "lock quality metrics no longer expose capability (q=%.1f)" % qv)
		_check(absf(float(metrics.get("quality", 0.0)) - qv) < 0.0001, "lock quality metrics report q=%.1f" % qv)
		var actual_required := float(metrics.get("required_dv", 0.0))
		var expected_required: float = expected_at_q1 / qv
		_check(absf(actual_required - expected_required) < 0.01, "required_dv at 10 km with q=%.1f is curve/q (%.3f vs %.3f)" % [qv, actual_required, expected_required])
		required_by_q[qv] = actual_required
	_check(absf(float(required_by_q[1.0]) - expected_at_q1) < 0.01, "q=1, no chaff threshold is unchanged (no hidden C multiplier)")
	_check(float(required_by_q[0.8]) > float(required_by_q[1.0]) and float(required_by_q[0.8]) > float(required_by_q[1.2]), "lower q raises required_dv, higher q lowers it")
	var metrics_no_launch: Dictionary = scene.get_node(WORLD + "MissileManager").call("get_debug_lock_metrics")
	var metrics_enemy_no_launch: Dictionary = scene.get_node(WORLD + "EnemyMissileManager").call("get_debug_lock_metrics")
	_check(not metrics_no_launch.has("capability") and not metrics_enemy_no_launch.has("capability"), "both managers' debug metrics omit capability")
	scene.queue_free()
	await _frames(2)

	print("MISSILE_QUALITY RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
