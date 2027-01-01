extends SceneTree

## RCS -> new multi-target radar tracking quality regression.
## RCS is a dimensionless q factor: required_dv = base / (rcs * chaff_factor).
## Search range/cone and level-1 detection stay unchanged.
## Run: godot --headless --fixed-fps 60 --path . --script tools/rcs_tracking_test.gd

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("RCS ", "PASS " if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _snapshot_for(system: Node, target: Node2D) -> Dictionary:
	for raw in system.call("get_snapshots"):
		if raw is Dictionary and (raw as Dictionary).get("target") == target:
			return raw
	return {}


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	for id in ["f35a_current", "su35s"]:
		var aircraft: Dictionary = GameConfig.get_official_aircraft(id)
		_check(aircraft.has("rcs") and is_equal_approx(float(aircraft.get("rcs", 0.0)), 1.0), "%s official config has neutral rcs=1.0" % id)
	var local_aircraft: Dictionary = GameConfig.get_aircraft("f35a_current")
	_check(local_aircraft.has("rcs") and is_equal_approx(float(local_aircraft.get("rcs", 0.0)), 1.0), "local aircraft config gains rcs=1.0 without changing its old values")
	var build_text := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://builds/windows/config/aircraft.json"))
	_check(build_text.contains("\"rcs\": 1.0"), "builds/windows/config/aircraft.json also contains rcs")
	var official: Dictionary = GameConfig.get_official_aircraft("f35a_current")
	var entries: Array = ConfigEditor.build_entries(0, official)
	var paths: Dictionary = {}
	for entry in entries:
		paths[str(entry.get("path", ""))] = entry
	_check(ConfigEditor.AIRCRAFT_META.has("rcs") and paths.has("rcs"), "ConfigEditor exposes the aircraft rcs field")
	var meta: Dictionary = ConfigEditor.AIRCRAFT_META.get("rcs", {})
	_check(float(meta.get("min", 0.0)) == 0.05 and float(meta.get("max", 0.0)) == 5.0, "ConfigEditor limits rcs to 0.05..5.0")

	# Runtime: same radar/target geometry, only target.rcs changes.
	GameSettings.debug_mode = true
	GameConfig.radar_test_mode = true
	GameConfig.ai_vs_ai_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameSettings.touch_mode = false
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_player_aircraft_official = false
	GameConfig.selected_ai_aircraft_official = false
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(5)
	var player := scene.get_node(WORLD + "PlayerFighter") as Node2D
	var radar_system: Node = scene.get_node(WORLD + "RadarSystem")
	var radar_node: Node = player.get_node("Radar")
	_check(is_equal_approx(float(player.get("rcs")), 1.0), "FlightController loads rcs from the aircraft config (default 1.0)")
	var snaps: Array = radar_system.call("get_snapshots")
	_check(not snaps.is_empty(), "RADAR TEST provides a live target snapshot")
	if snaps.is_empty():
		scene.queue_free()
		await _frames(2)
		print("RCS RESULT FAILURES: " + str(failures))
		quit(1)
		return
	var target := (snaps[0] as Dictionary).get("target") as Node2D
	_check(float((snaps[0] as Dictionary).get("rcs_quality", 0.0)) == 1.0, "rcs=1.0 produces the legacy tracking quality")
	var initial_count := snaps.size()
	_check(int((snaps[0] as Dictionary).get("level", 0)) >= 1, "the target is detected at level 1 before changing RCS")
	for case in [[0.5, 0.5, "half RCS doubles the base tracking gate"], [2.0, 2.0, "double RCS halves the base tracking gate"]]:
		target.set("rcs", float(case[0]))
		await _frames(2)
		var snap := _snapshot_for(radar_system, target)
		_check(not snap.is_empty(), "target stays detected with rcs=%s (search range unaffected)" % str(case[0]))
		if not snap.is_empty():
			var distance := float(snap.get("distance_km", 0.0))
			var x := clampf((distance - 1.0) / maxf(float(radar_node.get("search_range_km")) - 1.0, 0.0001), 0.0, 1.0)
			var base := float(radar_node.get("required_dv_min_kmh")) + (float(radar_node.get("required_dv_max_kmh")) - float(radar_node.get("required_dv_min_kmh"))) * pow(x, 3.0)
			var expected := base / (float(case[1]) * float(snap.get("chaff_factor", 1.0)))
			_check(absf(float(snap.get("rcs_quality", 0.0)) - float(case[1])) < 0.0001 and absf(float(snap.get("required_dv", 0.0)) - expected) < 0.05, "rcs=%s: %s" % [str(case[0]), str(case[2])])
	_check(radar_system.call("get_snapshots").size() == initial_count, "changing RCS does not change the level-1 detection roster")
	target.set("rcs", 0.0)
	await _frames(2)
	var low_snap := _snapshot_for(radar_system, target)
	_check(not low_snap.is_empty() and absf(float(low_snap.get("rcs_quality", 0.0)) - 0.05) < 0.0001, "rcs is clamped to the minimum 0.05")
	target.set("rcs", 100.0)
	await _frames(2)
	var high_snap := _snapshot_for(radar_system, target)
	_check(not high_snap.is_empty() and absf(float(high_snap.get("rcs_quality", 0.0)) - 5.0) < 0.0001, "rcs is clamped to the maximum 5.0")
	scene.queue_free()
	await _frames(2)
	GameConfig.radar_test_mode = false
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("RCS RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
