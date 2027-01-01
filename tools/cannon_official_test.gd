extends SceneTree

## Official F-35A cannon balance regression (2026-12-29):
## fire_rate_per_second 12 -> 5, muzzle_speed_kmh 3600 -> 3000.
## Run: godot --headless --fixed-fps 60 --path <project> --script tools/cannon_official_test.gd

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("CANNON_OFFICIAL ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	var official: Dictionary = GameConfig.get_official_aircraft("f35a_current")
	var cannon: Dictionary = official.get("cannon", {})
	_check(absf(float(cannon.get("fire_rate_per_second", 0.0)) - 5.0) < 0.0001, "official F-35A fire_rate_per_second is 5 rounds/s")
	_check(absf(float(cannon.get("muzzle_speed_kmh", 0.0)) - 3000.0) < 0.0001, "official F-35A muzzle_speed_kmh is 3000 km/h")
	_check(absf(float(cannon.get("max_ammo", 0.0)) - 60.0) < 0.0001, "official F-35A max_ammo is 60")
	_check(absf(float(cannon.get("burst_duration_seconds", 0.0)) - 2.0) < 0.0001 and absf(float(cannon.get("full_cool_seconds", 0.0)) - 3.0) < 0.0001 and absf(float(cannon.get("reload_seconds", 0.0)) - 10.0) < 0.0001, "official F-35A burst 2 s / full cool 3 s / reload 10 s stay unchanged")
	_check(absf(float(cannon.get("bullet_lifetime_seconds", 0.0)) - 3.5) < 0.0001, "official F-35A bullet lifetime is 3.5 s")

	# Fresh script instances carry defaults matching the new official preset.
	var fresh_player_cannon: Node = (load("res://scripts/cannon_manager.gd") as Script).new()
	var fresh_enemy_cannon: Node = (load("res://scripts/enemy_cannon_manager.gd") as Script).new()
	_check(absf(float(fresh_player_cannon.get("fire_rate_per_second")) - 5.0) < 0.0001 and absf(float(fresh_player_cannon.get("muzzle_speed_kmh")) - 3000.0) < 0.0001, "player CannonManager fallback defaults match 5 / 3000")
	_check(absf(float(fresh_enemy_cannon.get("fire_rate_per_second")) - 5.0) < 0.0001 and absf(float(fresh_enemy_cannon.get("muzzle_speed_kmh")) - 3000.0) < 0.0001, "enemy cannon fallback defaults match 5 / 3000")
	fresh_player_cannon.free()
	fresh_enemy_cannon.free()

	# Select OFFICIAL for both fighters and verify the runtime managers load the
	# new values through the official aliases; local editable config is untouched.
	GameSettings.debug_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.ai_vs_ai_mode = false
	GameSettings.touch_mode = false
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_player_aircraft_official = true
	GameConfig.selected_ai_aircraft_official = true
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(5)
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var enemy := world.get_node("EnemyFighter") as Node2D
	var player_cannon := world.get_node("CannonManager")
	var enemy_cannon := world.get_node("EnemyCannonManager")
	_check(str(player.get("aircraft_id")).begins_with("__official_player__") and str(enemy.get("aircraft_id")).begins_with("__official_ai__"), "both fighters are using official aircraft aliases")
	_check(absf(float(player_cannon.get("fire_rate_per_second")) - 5.0) < 0.0001 and absf(float(player_cannon.get("muzzle_speed_kmh")) - 3000.0) < 0.0001, "runtime player CannonManager loads official 5 rounds/s and 3000 km/h")
	_check(absf(float(player_cannon.get("heat_per_shot")) - 6.0) < 0.0001 and absf(float(player_cannon.get("cooling_per_second")) - 20.0) < 0.0001, "player heat model: 6 heat per shot, 20 per second cooling (2 s / 10 rounds overheat, 3 s full cool)")
	_check(absf(float(enemy_cannon.get("fire_rate_per_second")) - 5.0) < 0.0001 and absf(float(enemy_cannon.get("muzzle_speed_kmh")) - 3000.0) < 0.0001, "runtime enemy cannon manager loads official 5 rounds/s and 3000 km/h")
	_check(absf(float(enemy_cannon.get("heat_per_shot")) - 6.0) < 0.0001, "enemy heat model also derives 6 heat per shot at 5 rounds/s")
	_check(absf(float(player.get_node("Radar").get("search_range_km")) - 50.0) < 0.0001 and absf(float(enemy.get_node("Radar").get("search_range_km")) - 50.0) < 0.0001, "runtime official F-35A player and enemy radars load 50 km search range")
	_check(int(player_cannon.get("max_ammo")) == 60 and absf(float(player_cannon.get("bullet_lifetime_seconds")) - 3.5) < 0.0001, "runtime player CannonManager loads official 60 rounds and 3.5 s bullet lifetime")
	_check(int(enemy_cannon.get("max_ammo")) == 60 and absf(float(enemy_cannon.get("bullet_lifetime_seconds")) - 3.5) < 0.0001, "runtime enemy cannon manager loads official 60 rounds and 3.5 s bullet lifetime")
	var enemy_ai: Node = enemy.get("ai_controller")
	_check(enemy_ai != null and absf(float(enemy_ai.get("_gun_muzzle_speed_kmh")) - 3000.0) < 0.0001, "enemy AI lead calculation uses official muzzle speed 3000 km/h")
	scene.queue_free()
	await _frames(2)
	GameConfig.selected_player_aircraft_official = false
	GameConfig.selected_ai_aircraft_official = false
	GameConfig.clear_runtime_aircraft_aliases()
	GameSettings.touch_mode = false
	print("CANNON_OFFICIAL RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
