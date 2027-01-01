extends SceneTree

## Runtime integration regression (2026-12-30): official Su-35S selected for
## both sides through the official aliases must load its airframe, cannon,
## chaff/radar, 10-round loadout and official R-77-1 in the real battle scene.

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("SU35S_RUNTIME ", "PASS " if condition else "FAIL ", message)


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.001


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	GameConfig.clear_runtime_aircraft_aliases()
	GameConfig.selected_player_aircraft_id = "su35s"
	GameConfig.selected_ai_aircraft_id = "su35s"
	GameConfig.selected_player_aircraft_official = true
	GameConfig.selected_ai_aircraft_official = true
	GameConfig.ai_vs_ai_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.new_mechanics_classic_mode = false
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for _i in range(3):
		await physics_frame
	var player: Node2D = scene.get_node(WORLD + "PlayerFighter")
	var enemy: Node2D = scene.get_node(WORLD + "EnemyFighter")
	_check(str(player.get("aircraft_id")) == "__official_player__su35s" and str(enemy.get("aircraft_id")) == "__official_ai__su35s", "both fighters use the official Su-35S battle aliases")
	_check(_near(float(player.get("max_g")), 11.0) and _near(float(player.get("lift_corner_speed_kmh")), 450.0) and _near(float(player.get("full_turn_extra_drag")), 5.8) and _near(float(player.get("wave_drag_coeff")), 0.35), "Su-35S runtime controller loads 11G / corner 450 / full-turn drag 5.8 / wave C 0.35")
	_check(_near(float(player.get("empty_ab_acceleration_kmh_s")), 58.0) and _near(float(player.get("ab_top_speed_kmh")), 1850.0) and _near(float(player.get("full_load_ab_top_speed_kmh")), 1700.0), "Su-35S runtime controller loads 58 / AB 1850 / full-load AB 1700")
	_check(int(player.get("missile_count")) == 10 and int(player.get("max_missile_count")) == 10 and int(enemy.get("missile_count")) == 10, "both Su-35S start with 10/10 missiles")
	_check(_near(float(player.call("get_max_hit_points")), 140.0) and _near(float(enemy.call("get_max_hit_points")), 140.0), "both Su-35S start with 140 HP")
	var cannon: Node = scene.get_node(WORLD + "CannonManager")
	var enemy_cannon: Node = scene.get_node(WORLD + "EnemyCannonManager")
	_check(_near(float(cannon.get("damage_per_hit")), 25.0) and _near(float(enemy_cannon.get("damage_per_hit")), 25.0) and int(cannon.get("max_ammo")) == 35, "both cannon managers load Su-35S 25 damage / 35 rounds")
	var chaff: Node = scene.get_node(WORLD + "ChaffField")
	_check(int(chaff.call("get_remaining_charges", "player")) == 20 and int(chaff.call("get_remaining_charges", "ai")) == 20, "both Su-35S start with 20 chaff")
	var radar: Node = player.get_node("Radar")
	_check(_near(float(radar.get("search_range_km")), 40.0) and _near(float(radar.get("search_half_angle_deg")), 100.0), "Su-35S nose radar loads 40 km / 100-degree half-angle")

	var player_missiles: Node = scene.get_node(WORLD + "MissileManager")
	var enemy_missiles: Node = scene.get_node(WORLD + "EnemyMissileManager")
	var player_missile_id := str(player_missiles.get("_missile_id"))
	var enemy_missile_id := str(enemy_missiles.get("_missile_id"))
	_check(player_missile_id.begins_with("__official_missile__") and enemy_missile_id.begins_with("__official_missile__"), "both missile managers resolve official missile aliases")
	var loaded: Dictionary = GameConfig.get_missile(player_missile_id)
	_check(_near(float(loaded.get("propulsion", {}).get("power_seconds", 0.0)), 5.0) and _near(float(loaded.get("propulsion", {}).get("boost_acceleration_kmh_s", 0.0)), 800.0) and _near(float(loaded.get("propulsion", {}).get("drag_coeff", 0.0)), 0.000024), "Su-35S missile manager loads official R-77-1 propulsion 5s / 800 / 2.4e-5")
	_check(bool(player_missiles.call("try_fire_ai", enemy)), "player missile manager can launch from Su-35S in the real battle scene")
	var missile: Node2D = player_missiles.get("_last_missile")
	_check(missile != null and _near(float(missile.get("boost_acceleration_kmh_s")), 800.0) and _near(float(missile.get("power_seconds")), 5.0) and _near(float(missile.get("seeker_range_km")), 10.0) and _near(float(missile.get("turn_g_normal")), 26.0), "launched missile receives R-77-1 propulsion / seeker / 26G values")
	_check(int(player.get("missile_count")) == 9, "Su-35S launch consumes one of its 10 missiles")

	scene.queue_free()
	await process_frame
	GameConfig.clear_runtime_aircraft_aliases()
	print("SU35S_RUNTIME RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
