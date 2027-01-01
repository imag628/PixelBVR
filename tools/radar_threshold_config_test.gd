extends SceneTree

## Per-aircraft radar tracking-quality threshold config regression.

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("RADAR_THRESHOLD ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	var official: Dictionary = GameConfig.get_official_aircraft("f35a_current")
	var local: Dictionary = GameConfig.get_aircraft("f35a_current")
	for pair in [["official", official], ["local", local]]:
		var radar: Dictionary = (pair[1] as Dictionary).get("radar", {})
		_check(absf(float(radar.get("required_dv_min_kmh", -1.0)) - 20.0) < 0.0001 and absf(float(radar.get("required_dv_max_kmh", -1.0)) - 300.0) < 0.0001, "%s aircraft radar has configurable required_dv endpoints 20 / 300 km/h" % str(pair[0]))
		_check(absf(float(radar.get("track_seconds", -1.0)) - 2.0) < 0.0001 and absf(float(radar.get("drop_seconds", -1.0)) - 3.0) < 0.0001, "%s aircraft radar has configurable track/drop timers 2 / 3 s" % str(pair[0]))
	var official_radar: Dictionary = official.get("radar", {})
	var local_radar: Dictionary = local.get("radar", {})
	_check(absf(float(official_radar.get("search_range_km", 0.0)) - 50.0) < 0.0001, "official F-35A radar search_range_km is 50 km")
	_check(absf(float(local_radar.get("search_range_km", 0.0)) - 40.0) < 0.0001, "local editable aircraft config keeps its 40 km radar range untouched")
	var build_file := FileAccess.open(ProjectSettings.globalize_path("res://builds/windows/config/aircraft.json"), FileAccess.READ)
	_check(build_file != null and build_file.get_as_text().contains("required_dv_min_kmh") and build_file.get_as_text().contains("required_dv_max_kmh"), "builds/windows/config/aircraft.json radar block also has the threshold endpoints")
	_check(build_file != null and build_file.get_as_text().contains("track_seconds") and build_file.get_as_text().contains("drop_seconds"), "builds/windows/config/aircraft.json radar block also has track_seconds/drop_seconds")
	var entries: Array = ConfigEditor.build_entries(0, official)
	var paths: Dictionary = {}
	for entry in entries:
		paths[str(entry.get("path", ""))] = entry
	_check(paths.has("radar.required_dv_min_kmh") and paths.has("radar.required_dv_max_kmh"), "ConfigEditor lists radar.required_dv_min_kmh and max_kmh")
	_check(paths.has("radar.track_seconds") and paths.has("radar.drop_seconds"), "ConfigEditor lists radar.track_seconds and radar.drop_seconds")
	# Reversed endpoints must fail validation; restored min<=max must pass.
	if paths.has("radar.required_dv_min_kmh") and paths.has("radar.required_dv_max_kmh"):
		(paths["radar.required_dv_min_kmh"] as Dictionary)["text"] = "400"
		(paths["radar.required_dv_max_kmh"] as Dictionary)["text"] = "300"
		(paths["radar.required_dv_min_kmh"] as Dictionary)["error"] = ""
		(paths["radar.required_dv_max_kmh"] as Dictionary)["error"] = ""
		var bad: Dictionary = ConfigEditor.validate_all(0, entries)
		_check(not bool(bad.get("ok", true)), "ConfigEditor rejects radar required_dv_min_kmh > required_dv_max_kmh")
		(paths["radar.required_dv_min_kmh"] as Dictionary)["text"] = "20"
		(paths["radar.required_dv_max_kmh"] as Dictionary)["text"] = "300"
		(paths["radar.required_dv_min_kmh"] as Dictionary)["error"] = ""
		(paths["radar.required_dv_max_kmh"] as Dictionary)["error"] = ""
		var good: Dictionary = ConfigEditor.validate_all(0, entries)
		_check(bool(good.get("ok", false)), "ConfigEditor accepts 20 / 300 radar thresholds")
	var fresh_radar: Node2D = (load("res://scripts/radar.gd") as GDScript).new()
	fresh_radar.call("apply_config", {"search_range_km": 40.0, "search_half_angle_deg": 60.0, "required_dv_min_kmh": 10.0, "required_dv_max_kmh": 100.0, "track_seconds": 0.5, "drop_seconds": 0.4})
	_check(absf(float(fresh_radar.get("required_dv_min_kmh")) - 10.0) < 0.0001 and absf(float(fresh_radar.get("required_dv_max_kmh")) - 100.0) < 0.0001, "Radar.apply_config loads per-aircraft required_dv endpoints")
	_check(absf(float(fresh_radar.get("track_seconds")) - 0.5) < 0.0001 and absf(float(fresh_radar.get("drop_seconds")) - 0.4) < 0.0001, "Radar.apply_config loads per-aircraft track_seconds/drop_seconds")
	fresh_radar.call("apply_config", {"required_dv_min_kmh": -5.0, "required_dv_max_kmh": -1.0})
	_check(float(fresh_radar.get("required_dv_min_kmh")) >= 0.0 and float(fresh_radar.get("required_dv_max_kmh")) >= float(fresh_radar.get("required_dv_min_kmh")), "Radar clamps min>=0 and max>=min")
	fresh_radar.call("apply_config", {"track_seconds": 0.0, "drop_seconds": -1.0})
	_check(float(fresh_radar.get("track_seconds")) >= 0.001 and float(fresh_radar.get("drop_seconds")) >= 0.001, "Radar clamps track_seconds/drop_seconds to >=0.001 s")
	fresh_radar.free()

	# Runtime: RadarSystem uses the player aircraft's Radar fields, not constants.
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
	var radar_node := player.get_node("Radar")
	var system: Node = scene.get_node(WORLD + "RadarSystem")
	radar_node.set("required_dv_min_kmh", 10.0)
	radar_node.set("required_dv_max_kmh", 100.0)
	await _frames(3)
	var snapshots: Array = system.call("get_snapshots")
	_check(not snapshots.is_empty(), "RADAR TEST has an active target snapshot for threshold runtime check")
	if not snapshots.is_empty():
		var snapshot: Dictionary = snapshots[0]
		var distance_km := float(snapshot.get("distance_km", 0.0))
		var x := clampf((distance_km - 1.0) / (float(radar_node.get("search_range_km")) - 1.0), 0.0, 1.0)
		var expected := 10.0 + (100.0 - 10.0) * pow(x, 3.0)
		_check(absf(float(snapshot.get("required_dv", -1.0)) - expected) < 0.05, "RadarSystem computes required_dv from the aircraft's configured 10/100 thresholds (not global 20/300)")
	# Runtime timer: shorten level-up to 0.5 s; within 0.8 s at least one target
	# must be tracked, which would not happen with the old fixed 2 s timer.
	radar_node.set("track_seconds", 0.5)
	radar_node.set("drop_seconds", 0.4)
	await _frames(46)
	var tracked_found := false
	for s in system.call("get_snapshots"):
		if int((s as Dictionary).get("level", 0)) >= 2:
			tracked_found = true
			break
	_check(tracked_found, "RadarSystem uses the aircraft's configured short track_seconds instead of the old fixed 2 s")
	scene.queue_free()
	await _frames(2)
	GameConfig.radar_test_mode = false
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("RADAR_THRESHOLD RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
