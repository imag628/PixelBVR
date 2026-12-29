extends SceneTree

## Regression for the removal of the aircraft RWR warning-response half-angle
## (`rwr.enemy_tracking_warning_half_angle_deg`) on 2026-12-29.
## Run: godot --headless --fixed-fps 60 --path <project> --script tools/warning_half_angle_removal_test.gd

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("RWR_PARAM ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	var local_aircraft: Dictionary = GameConfig.get_aircraft("f35a_current")
	var official_aircraft: Dictionary = GameConfig.get_official_aircraft("f35a_current")
	_check(not local_aircraft.has("rwr") and not official_aircraft.has("rwr"), "local and official aircraft JSON no longer contain an rwr block")
	_check(not (local_aircraft.get("rwr", {}) as Dictionary).has("enemy_tracking_warning_half_angle_deg"), "local aircraft JSON has no warning-response half-angle field")
	var build_path := ProjectSettings.globalize_path("res://builds/windows/config/aircraft.json")
	var build_file := FileAccess.open(build_path, FileAccess.READ)
	_check(build_file != null, "builds/windows/config/aircraft.json is readable")
	if build_file != null:
		var build_text := build_file.get_as_text()
		_check(not build_text.contains("\"rwr\"") and not build_text.contains("enemy_tracking_warning_half_angle_deg"), "builds/windows/config/aircraft.json copy also has the rwr block/field removed")
		_check(JSON.parse_string(build_text) != null, "builds/windows/config/aircraft.json remains valid JSON")
	var entries: Array = ConfigEditor.build_entries(0, official_aircraft)
	var has_rwr_path := false
	for entry in entries:
		if str(entry.get("path", "")).begins_with("rwr."):
			has_rwr_path = true
	_check(not has_rwr_path, "ConfigEditor no longer lists any rwr.* aircraft field")
	_check(not ConfigEditor.AIRCRAFT_META.has("rwr.enemy_tracking_warning_half_angle_deg"), "ConfigEditor AIRCRAFT_META has no warning-response half-angle entry")
	var ui_json: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://localization/ui.json"))
	_check(ui_json is Dictionary and not (ui_json as Dictionary).get("en", {}).has("敌跟踪告警响应半角（°）"), "English localization no longer contains the warning-response half-angle label")

	# Runtime: FlightController no longer exposes the property, and old RwrHud is all-aspect.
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
	await _frames(6)
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var enemy := world.get_node("EnemyFighter") as Node2D
	var old_rwr := world.get_node("RwrHud") as Node2D
	_check(player.get("enemy_tracking_warning_half_angle_deg") == null, "FlightController no longer exposes enemy_tracking_warning_half_angle_deg")
	var to_enemy := enemy.global_position - player.global_position
	# Point the player directly away from the enemy (the removed 90-degree
	# front-hemisphere filter would have hidden the white warning previously).
	player.rotation = to_enemy.angle() + PI + PI * 0.5
	enemy.set("radar_locked", true)
	_check(bool(old_rwr.call("_should_show_warning")), "legacy RwrHud shows its white warning even with the player facing directly away (all-aspect)")
	_check((Vector2.UP.rotated(player.rotation).dot(to_enemy.normalized()) < -0.99), "test player is indeed facing away from the enemy")
	scene.queue_free()
	await _frames(2)
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("RWR_PARAM RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
