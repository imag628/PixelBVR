extends SceneTree

## Official aircraft/missile pool integration regression (2026-12-30):
## Su-35S + R-77-1 profiles, F-35A chaff tuning, official-to-official missile
## alias resolution and Quickstart's official random pool.

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("OFFICIAL_POOL ", "PASS " if condition else "FAIL ", message)


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.0001


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	var aircraft_ids: Array = GameConfig.get_official_aircraft_ids()
	var missile_ids: Array = GameConfig.get_official_missile_ids()
	_check(aircraft_ids.has("f35a_current") and aircraft_ids.has("su35s"), "official aircraft roster contains F-35A and Su-35S")
	_check(missile_ids.has("aim_120d") and missile_ids.has("r77_1"), "official missile roster contains AIM-120D and R-77-1")

	var su: Dictionary = GameConfig.get_official_aircraft("su35s")
	var su_flight: Dictionary = su.get("flight", {})
	_check(str(su.get("display_name", "")) == "Su-35S" and str(su.get("description", "")) == "双发重型超机动制空机" and str(su.get("visual", {}).get("aircraft_sprite", "")) == "res://assets/sprites/player_su35s.png", "Su-35S uses its dedicated 188x188 HD sprite and designed name/description")
	_check(_near(float(su_flight.get("empty_ab_acceleration_kmh_s", 0.0)), 58.0) and _near(float(su_flight.get("dry_top_speed_kmh", 0.0)), 1200.0) and _near(float(su_flight.get("ab_top_speed_kmh", 0.0)), 1850.0) and _near(float(su_flight.get("wave_drag_coeff", 0.0)), 0.35), "Su-35S power: 58 / dry 1200 / AB 1850 / wave C=0.35")
	_check(_near(float(su_flight.get("max_g", 0.0)), 11.0) and _near(float(su_flight.get("lift_corner_speed_kmh", 0.0)), 450.0) and _near(float(su_flight.get("low_speed_turn_rate_cap_deg_s", 0.0)), 38.0), "Su-35S agility: 11G / lift corner 450 / turn-rate cap 38")
	_check(_near(float(su_flight.get("full_turn_extra_drag", 0.0)), 5.8) and _near(float(su_flight.get("deep_stall_speed_kmh", 0.0)), 230.0) and _near(float(su_flight.get("steer_rate_per_s", 0.0)), 2.4), "Su-35S agility: turn drag 5.8 / deep stall 230 / steer rate 2.4")
	var su_loadout: Dictionary = su.get("loadout", {})
	_check(int(su_loadout.get("max_missile_count", 0)) == 10 and str(su_loadout.get("missile_id", "")) == "r77_1" and _near(float(su_loadout.get("full_load_mass_increase", 0.0)), 0.15) and _near(float(su_loadout.get("full_load_ab_top_speed_kmh", 0.0)), 1700.0), "Su-35S loadout: 10 x r77_1, +15% mass, full-load AB top 1700")
	_check(_near(float(su.get("defense", {}).get("hit_points", 0.0)), 140.0), "Su-35S has 140 hit points")
	var su_cannon: Dictionary = su.get("cannon", {})
	_check(_near(float(su_cannon.get("damage_per_hit", 0.0)), 25.0) and _near(float(su_cannon.get("fire_rate_per_second", 0.0)), 3.0) and int(su_cannon.get("max_ammo", 0)) == 35, "Su-35S cannon: 25 damage / 3 per second / 35 rounds")
	_check(_near(float(su_cannon.get("burst_duration_seconds", 0.0)), 3.0) and _near(float(su_cannon.get("full_cool_seconds", 0.0)), 3.5) and _near(float(su_cannon.get("reload_seconds", 0.0)), 12.0) and _near(float(su_cannon.get("muzzle_speed_kmh", 0.0)), 2900.0) and _near(float(su_cannon.get("bullet_lifetime_seconds", 0.0)), 3.3), "Su-35S cannon: burst 3s / cool 3.5s / reload 12s / muzzle 2900 / lifetime 3.3")
	var su_radar: Dictionary = su.get("radar", {})
	_check(_near(float(su_radar.get("search_range_km", 0.0)), 40.0) and _near(float(su_radar.get("search_half_angle_deg", 0.0)), 100.0) and _near(float(su_radar.get("required_dv_min_kmh", 0.0)), 50.0) and _near(float(su_radar.get("required_dv_max_kmh", 0.0)), 400.0) and _near(float(su_radar.get("track_seconds", 0.0)), 3.0) and _near(float(su_radar.get("drop_seconds", 0.0)), 3.0), "Su-35S radar: 40km / 100deg / 50-400 / track 3s / drop 3s")
	_check(_near(float(su.get("countermeasures", {}).get("chaff_charges", 0.0)), 20.0) and _near(float(su.get("countermeasures", {}).get("chaff_replenish_seconds", 0.0)), 6.0), "Su-35S countermeasures: 20 chaff / 6s")

	var f35: Dictionary = GameConfig.get_official_aircraft("f35a_current")
	_check(_near(float(f35.get("countermeasures", {}).get("chaff_charges", 0.0)), 18.0) and _near(float(f35.get("countermeasures", {}).get("chaff_replenish_seconds", 0.0)), 7.0), "official F-35A countermeasures: 18 chaff / 7s")
	var local_f35: Dictionary = GameConfig.get_aircraft("f35a_current")
	_check(_near(float(local_f35.get("countermeasures", {}).get("chaff_charges", 0.0)), 20.0) and _near(float(local_f35.get("countermeasures", {}).get("chaff_replenish_seconds", 0.0)), 6.0), "local F-35A copy keeps 20 chaff / 6s")

	var r77: Dictionary = GameConfig.get_official_missile("r77_1")
	_check(str(r77.get("display_name", "")) == "R-77-1" and str(r77.get("description", "")) == "短程高机动主动雷达空空导弹", "R-77-1 name/description")
	var rv: Dictionary = r77.get("visual", {})
	_check(str(rv.get("boost_sprite", "")) == "res://assets/sprites/r77_1_boost.png" and str(rv.get("glide_sprite", "")) == "res://assets/sprites/r77_1_glide.png" and _near(float(rv.get("trail_rate", 0.0)), 25.0) and _near(float(rv.get("world_scale", 0.0)), 0.09) and _near(float(rv.get("tail_offset_px", 0.0)), 58.0), "R-77-1 uses dedicated 4x sprites at 60% of legacy footprint (world_scale 0.09) with tail offset 58")
	var rp: Dictionary = r77.get("propulsion", {})
	_check(_near(float(rp.get("power_seconds", 0.0)), 5.0) and _near(float(rp.get("boost_acceleration_kmh_s", 0.0)), 800.0) and _near(float(rp.get("drag_coeff", 0.0)), 0.000024) and _near(float(rp.get("self_destruct_speed_kmh", 0.0)), 500.0), "R-77-1 propulsion: 5s / 800 / drag 2.4e-5 / self-destruct 500")
	var ra: Dictionary = r77.get("agility", {})
	_check(_near(float(ra.get("turn_g_normal", 0.0)), 26.0) and _near(float(ra.get("turn_g_deadtime", 0.0)), 6.0) and _near(float(ra.get("turn_deadtime_seconds", 0.0)), 2.5) and _near(float(ra.get("turn_rate_cap_deg_s", 0.0)), 65.0) and _near(float(ra.get("lift_corner_speed_kmh", 0.0)), 600.0) and _near(float(ra.get("turn_drag_c", 0.0)), 3.0), "R-77-1 agility: 26G / 6G 2.5s / 65deg/s / corner 600 / turn drag 3")
	var rs: Dictionary = r77.get("seeker", {})
	_check(_near(float(rs.get("range_km", 0.0)), 10.0) and _near(float(rs.get("search_half_angle_deg", 0.0)), 20.0) and _near(float(rs.get("track_half_angle_deg", 0.0)), 60.0), "R-77-1 seeker: 10km / search 20deg / track 60deg")
	var rl: Dictionary = r77.get("lock_quality", {})
	_check(_near(float(rl.get("quality_roll_min", 0.0)), 0.9) and _near(float(rl.get("quality_roll_max", 0.0)), 1.1) and _near(float(rl.get("required_dv_min_kmh", 0.0)), 80.0) and _near(float(rl.get("required_dv_max_kmh", 0.0)), 300.0) and _near(float(rl.get("low_quality_grace_seconds", 0.0)), 2.5), "R-77-1 lock quality: q 0.9-1.1 / thresholds 80-300 / grace 2.5s")
	var rw: Dictionary = r77.get("warhead", {})
	_check(_near(float(rw.get("fuse_radius_km", 0.0)), 0.2) and bool(rw.get("proximity_fuse_enabled", false)), "R-77-1 warhead: 0.2km proximity fuse enabled")
	var local_r77: Dictionary = GameConfig.get_missile("r77_1")
	_check(not local_r77.is_empty() and _near(float(local_r77.get("propulsion", {}).get("boost_acceleration_kmh_s", 0.0)), 800.0), "local/bundled weapon list gains an incremental r77_1 entry for custom references")

	# Official selections must resolve to official missile data, not local edits.
	GameConfig.clear_runtime_aircraft_aliases()
	GameConfig.register_runtime_aircraft_alias("__test_official_player__su35s", su, true)
	var su_alias_missile := GameConfig.get_missile_id_for_aircraft("__test_official_player__su35s")
	var su_loaded_missile := GameConfig.get_missile(su_alias_missile)
	_check(su_alias_missile.begins_with("__official_missile__") and _near(float(su_loaded_missile.get("propulsion", {}).get("power_seconds", 0.0)), 5.0) and _near(float(su_loaded_missile.get("propulsion", {}).get("boost_acceleration_kmh_s", 0.0)), 800.0), "official Su-35S alias resolves to the official R-77-1 (5s / 800)")
	GameConfig.register_runtime_aircraft_alias("__test_official_player__f35a", f35, true)
	var f35_alias_missile := GameConfig.get_missile_id_for_aircraft("__test_official_player__f35a")
	var f35_loaded_missile := GameConfig.get_missile(f35_alias_missile)
	_check(f35_alias_missile.begins_with("__official_missile__") and _near(float(f35_loaded_missile.get("propulsion", {}).get("boost_acceleration_kmh_s", 0.0)), 600.0) and _near(float(f35_loaded_missile.get("propulsion", {}).get("drag_coeff", 0.0)), 0.000018), "official F-35A alias resolves to the official AIM-120D (600 / 1.8e-5), not the local old tuning")
	GameConfig.register_runtime_aircraft_alias("__test_local_f35a", local_f35)
	var local_missile_id := GameConfig.get_missile_id_for_aircraft("__test_local_f35a")
	var local_loaded_missile := GameConfig.get_missile(local_missile_id)
	_check(local_missile_id == "aim_120d" and _near(float(local_loaded_missile.get("propulsion", {}).get("boost_acceleration_kmh_s", 0.0)), 519.86038542), "local alias still resolves to its own local AIM-120D data")
	GameConfig.clear_runtime_aircraft_aliases()

	# Quickstart now randomizes the official roster and keeps official flags.
	var menu: Control = (load("res://scripts/main_menu.gd") as GDScript).new()
	var seen: Dictionary = {}
	var all_official := true
	for _i in range(200):
		menu.call("_pick_random_aircraft_ids")
		var pid := str(GameConfig.selected_player_aircraft_id)
		var aid := str(GameConfig.selected_ai_aircraft_id)
		seen[pid] = true
		seen[aid] = true
		if not GameConfig.selected_player_aircraft_official or not GameConfig.selected_ai_aircraft_official or not aircraft_ids.has(pid) or not aircraft_ids.has(aid):
			all_official = false
	_check(all_official, "Quickstart's 200 draws all pick official aircraft IDs and set official flags")
	_check(seen.has("f35a_current") and seen.has("su35s"), "Quickstart random pool includes both official aircraft across draws")
	menu.free()
	loc_set_en_translations_check()
	print("OFFICIAL_POOL RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)


func loc_set_en_translations_check() -> void:
	var loc: Node = root.get_node("Loc")
	loc.call("set_language", "en")
	_check(str(loc.call("tr_display", "双发重型超机动制空机")).begins_with("Twin-engine"), "Su-35S description has an English localization")
	_check(str(loc.call("tr_display", "短程高机动主动雷达空空导弹")).begins_with("Short-range"), "R-77-1 description has an English localization")
	loc.call("set_language", "zh_CN")
