extends SceneTree

## 5 VS 5 formal mode regression (local PvE). Run:
## godot --headless --fixed-fps 60 --path . --script tools/five_v_five_test.gd

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _watchdog_timeout() -> void:
	print("5V5 RESULT FAILURES: WATCHDOG TIMEOUT")
	quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("5V5 ", "PASS " if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _ui_frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _new_scene(seed_value: int = 20261231) -> Control:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.ai_vs_ai_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameConfig.five_v_five_mode = true
	GameConfig.selected_player_aircraft_id = "f35a_current"
	GameConfig.selected_player_aircraft_official = true
	GameConfig.selected_ai_aircraft_id = "f35a_current"
	GameConfig.selected_ai_aircraft_official = true
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	scene.set("spawn_seed", seed_value)
	root.add_child(scene)
	await _frames(3)
	return scene


func _radar_for(controller: Node, unit: Node2D) -> Node:
	return controller.get("_radars").get(str(unit.get("unit_id")))


func _nearest_enemy(from_unit: Node2D, controller: Node, team: String) -> Node2D:
	var list: Array = controller.get("_red") if team == "blue" else controller.get("_blue")
	var best: Node2D = null
	var best_d := INF
	for raw in list:
		var target := raw as Node2D
		if target == null or not bool(target.get("alive")):
			continue
		var d: float = from_unit.global_position.distance_squared_to(target.global_position)
		if d < best_d:
			best_d = d
			best = target
	return best


func _run() -> void:
	var watchdog := create_timer(45.0, true, false, true)
	watchdog.timeout.connect(_watchdog_timeout)
	var scene := await _new_scene(20261231)
	var controller: Node = scene.get_node("SquadBattleController")
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var blue: Array = controller.get("_blue")
	var red: Array = controller.get("_red")
	var units: Array = controller.get("_units")
	var hud := scene.get_node("SquadHud")

	# --------------------------------------------------------------- startup
	_check(units.size() == 10 and blue.size() == 5 and red.size() == 5, "10 independent units: BLUE 5 + RED 5")
	_check(blue[0] == player, "BLUE 1 is the human PlayerFighter")
	var all_team := true
	var all_unique := true
	var seen_ids: Dictionary = {}
	var all_ai_ids: Array = []
	for i in range(5):
		var b := blue[i] as Node2D
		var r := red[i] as Node2D
		if str(b.get("team_id")) != "blue" or str(r.get("team_id")) != "red":
			all_team = false
		if str(b.get("unit_id")) != "blue_%d" % (i + 1) or str(r.get("unit_id")) != "red_%d" % (i + 1):
			all_unique = false
		if i > 0:
			all_ai_ids.append(str(b.get("aircraft_id")))
		all_ai_ids.append(str(r.get("aircraft_id")))
	_check(all_team and all_unique, "team ids and unit ids/callsigns are complete and unique")
	var official_ids: Array = []
	for raw in GameConfig.get_official_aircraft_ids():
		official_ids.append("__official_squad__" + str(raw))
	var all_ai_official := true
	var distinct_ai_models: Dictionary = {}
	for unit_id in all_ai_ids:
		if not official_ids.has(unit_id):
			all_ai_official = false
		distinct_ai_models[unit_id] = true
	_check(all_ai_official, "all 9 AI aircraft use canonical official aliases")
	_check(str(player.get("aircraft_id")) == "__official_player__f35a_current", "human player uses the selected official F-35A alias")
	_check(distinct_ai_models.size() >= 2, "the seeded AI roster is a genuine mixed official roster")
	var diffs: Array = []
	for i in range(1, 5):
		diffs.append(int(blue[i].get("ai_difficulty_index")))
	for r in red:
		diffs.append(int(r.get("ai_difficulty_index")))
	var diff_distinct: Dictionary = {}
	var diff_valid := true
	for d in diffs:
		diff_distinct[d] = true
		if int(d) != 2 and int(d) != 3:
			diff_valid = false
	_check(diff_valid and diff_distinct.size() >= 2, "the 9 AI difficulties are independently FullSim(2) or ExPower(3), and mixed")

	# Weighted sampler distribution (independent fixed-seed RNG, no game state).
	var rng := RandomNumberGenerator.new()
	rng.seed = 987654321
	var hist := [0, 0, 0, 0]
	for _i in range(10000):
		hist[int(scene.call("_five_weighted_difficulty", rng))] += 1
	_check(hist[0] == 0 and hist[1] == 0, "5v5 never rolls Arcade or Realistic")
	_check(absf(float(hist[2]) / 100.0 - 50.0) < 2.5, "FullSim is selected ~50%")
	_check(absf(float(hist[3]) / 100.0 - 50.0) < 2.5, "ExPower is selected ~50%")

	# Formation.
	var y_center_km := float(controller.get("spawn_y_km"))
	var y_center_px := GameUnits.km_to_world_pixels(y_center_km)
	var x_blue := GameUnits.km_to_world_pixels(10.0)
	var x_red := GameUnits.km_to_world_pixels(90.0)
	var blue_off := [0.0, -24.0, -12.0, 12.0, 24.0]
	var red_off := [-24.0, -12.0, 0.0, 12.0, 24.0]
	var formation_ok := true
	var facing_ok := true
	for i in range(5):
		var b := blue[i] as Node2D
		var r := red[i] as Node2D
		if absf(b.global_position.x - x_blue) > 4.0 or absf(b.global_position.y - (y_center_px + GameUnits.km_to_world_pixels(float(blue_off[i])))) > 12.0:
			formation_ok = false
		if absf(r.global_position.x - x_red) > 4.0 or absf(r.global_position.y - (y_center_px + GameUnits.km_to_world_pixels(float(red_off[i])))) > 12.0:
			formation_ok = false
		for raw_aircraft in [b, r]:
			var aircraft := raw_aircraft as Node2D
			var forward: Vector2 = Vector2.UP.rotated(aircraft.global_rotation)
			var toward_center: Vector2 = (GameUnits.MAP_CENTER - aircraft.global_position).normalized()
			if forward.dot(toward_center) < 0.999:
				facing_ok = false
	_check(formation_ok, "spawn: x=10/90, shared centre, vertical offsets -24/-12/0/+12/+24 km")
	_check(facing_ok, "all ten aircraft face the map centre")

	# Radar + RWR target exclusion.
	var radar_targets_only_enemies := true
	var radar_accept_input_ok := true
	for raw_unit in units:
		var unit := raw_unit as Node2D
		var radar := _radar_for(controller, unit)
		if radar == null:
			radar_targets_only_enemies = false
			continue
		var targets: Array = radar.call("get_seeker_targets")
		if targets.size() != 5:
			radar_targets_only_enemies = false
		for t in targets:
			if str(t.get("team_id")) == str(unit.get("team_id")):
				radar_targets_only_enemies = false
		if bool(radar.get("accept_input")) != (unit == player):
			radar_accept_input_ok = false
	_check(radar_targets_only_enemies, "every unit's radar target list has exactly the 5 hostile aircraft and zero friendlies")
	_check(radar_accept_input_ok, "only the human player's RadarSystem accepts Q/X input")
	var player_radar := _radar_for(controller, player)
	_check(player_radar.name == "SquadRadar_blue_1", "the player's multi-target radar is mounted and named")
	_check(world.get_node("RadarRwrHud").get("_sources").size() == 5 and world.get_node("RadarRwrHud").get("_enemy_missile_managers").size() == 5, "player RWR watches five red radars and five red missile launchers")
	var rwr := world.get_node("RadarRwrHud")
	var rwr_targets_are_player_only := true
	for source in rwr.get("_sources"):
		var src_radar: Node = source["radar"]
		for snap in src_radar.call("get_snapshots"):
			if snap.get("target") != player:
				rwr_targets_are_player_only = false
	# (No snapshots yet at 80 km, so also assert source emitters are all red.)
	for source in rwr.get("_sources"):
		if str((source["emitter"] as Node2D).get("team_id")) != "red":
			rwr_targets_are_player_only = false
	_check(rwr_targets_are_player_only, "RWR sources only include red radars and red missile managers")

	# AI target == nearest enemy initially (radar has no contacts at 80 km).
	var nearest_ok := true
	var ai_team_ok := true
	for raw in blue:
		var b := raw as Node2D
		if b != player and b.get("ai_controller") == null:
			ai_team_ok = false
	for i in range(1, 5):
		var blue_node := blue[i] as Node2D
		var ai_blue: Node = blue_node.get("ai_controller")
		if ai_blue == null or not bool(ai_blue.get("_use_new_ai")) or ai_blue.get("_new_radar") != _radar_for(controller, blue_node):
			ai_team_ok = false
		if ai_blue != null and ai_blue.get("player") != _nearest_enemy(blue_node, controller, "blue"):
			nearest_ok = false
	for r in red:
		var red_node := r as Node2D
		var ai_red: Node = red_node.get("ai_controller")
		if ai_red == null or not bool(ai_red.get("_use_new_ai")) or ai_red.get("_new_radar") != _radar_for(controller, red_node):
			ai_team_ok = false
		if ai_red != null and ai_red.get("player") != _nearest_enemy(red_node, controller, "red"):
			nearest_ok = false
	_check(ai_team_ok, "all 9 AI have their own squad AI/radar and the player has no AI controller")
	_check(nearest_ok, "each AI starts with the nearest enemy as its opening target hint")
	_check(player.get("ai_controller") == null and not bool(player.get("ai_controlled")), "BLUE 1 remains manually controlled")

	# HUD / minimap / legacy cleanup.
	_check(hud != null and hud.visible, "SquadHud exists")
	var hud_consts: Dictionary = hud.get_script().get_script_constant_map()
	_check(is_equal_approx(float(hud_consts.get("BAR_HEIGHT", 0.0)), 16.0), "survival bars are 16 px tall")
	_check(is_equal_approx(float(hud_consts.get("BAR_FULL_WIDTH", 0.0)), 240.0) and is_equal_approx(float(hud_consts.get("BAR_GAP", 0.0)), 36.0), "bars are 240 px full, 36 px centre gap")
	_check(hud_consts.get("BLUE_COLOR") == Color(30.0 / 255.0, 136.0 / 255.0, 229.0 / 255.0) and hud_consts.get("RED_COLOR") == Color(217.0 / 255.0, 61.0 / 255.0, 72.0 / 255.0), "HUD uses darkened blue #1E88E5 / red #D93D48")
	_check(is_equal_approx(float(hud_consts.get("KILL_DURATION", 0.0)), 2.0), "kill lines last 2 seconds each")
	var minimap := scene.get_node("Minimap")
	_check(minimap.get("_graded_radar") == player_radar and minimap.get("_friendly_units").size() == 5, "minimap uses player radar contacts and a separate 5-unit friendly list")
	_check(minimap.get("_friendly_missile_managers").size() == 5, "minimap friendly missile stars include all five blue launchers")
	_check(scene.get_node("RadarReadoutHud") != null and world.get_node("RadarMarksWorld") != null, "player new-radar readout/world marks are mounted")
	var squad_rwr := world.get_node_or_null("RadarRwrHud")
	var squad_audio := scene.get_node_or_null("BattleAudio")
	_check(squad_rwr != null and squad_rwr.has_signal("lock_tone_peak") and squad_audio != null and squad_rwr.is_connected("lock_tone_peak", Callable(squad_audio, "_on_lock_tone_peak")), "5v5 new RWR white-ring warning drives the legacy radar-lock audio pool")
	var touch_controls := scene.get_node("TouchControls")
	_check(touch_controls.call("_radar_buttons_enabled") and touch_controls.get("_radar_system") == player_radar, "5v5 touch radar CYCLE/LOCK buttons resolve the player's per-unit radar")
	_check(not scene.get_node("LockHud").visible and not world.get_node("LockBearing").visible and not world.get_node("RwrHud").visible and not scene.get_node("EnemyMissileReadout").visible, "legacy 1v1 lock/RWR/missile readout widgets are hidden")
	_check(scene.get_node_or_null("MatchResultController") == null and scene.get_node_or_null("DebugViewController") == null, "5v5 uses its own result/spectator flow, not 1v1 controllers")
	var counts: Dictionary = controller.call("get_team_alive_counts")
	_check(int(counts["blue"]) == 5 and int(counts["red"]) == 5, "both teams start with 5 alive")

	# Chaff owners + independence.
	var chaff: Node = world.get_node("ChaffField")
	var owners: Dictionary = chaff.get("_owners")
	var all_chaff_registered := true
	for raw in units:
		var uid := "player" if raw == player else str(raw.get("unit_id"))
		if not owners.has(uid):
			all_chaff_registered = false
	_check(all_chaff_registered and owners.size() == 11, "chaff field registers player + all 9 AI (plus the unused legacy ai key)")
	var p_chaff_before := int(chaff.call("get_remaining_charges", "player"))
	var b2_chaff_before := int(chaff.call("get_remaining_charges", "blue_2"))
	var r1_chaff_before := int(chaff.call("get_remaining_charges", "red_1"))
	var p_deploy: bool = bool(chaff.call("try_deploy_player"))
	var r_deploy: bool = bool(chaff.call("try_deploy_owner", "red_1"))
	_check(p_deploy and int(chaff.call("get_remaining_charges", "player")) == p_chaff_before - 1, "player chaff release only decrements the player's stock")
	_check(r_deploy and int(chaff.call("get_remaining_charges", "red_1")) == r1_chaff_before - 1, "red_1 chaff release uses its own owner bucket")
	_check(int(chaff.call("get_remaining_charges", "blue_2")) == b2_chaff_before, "an unrelated wingman's chaff stock is untouched")

	# Missile managers: independent ammo, enemy-only target guard.
	var missile_by_unit: Dictionary = controller.get("_missile_by_unit")
	var cannon_by_unit: Dictionary = controller.get("_cannon_by_unit")
	var distinct_missile_mgrs: Dictionary = {}
	var distinct_cannon_mgrs: Dictionary = {}
	for raw in units:
		var u := raw as Node2D
		var mm = missile_by_unit.get(str(u.get("unit_id")))
		var cm = cannon_by_unit.get(str(u.get("unit_id")))
		if mm == null or cm == null or mm.get("_player") != u or cm.get("_player") != u:
			distinct_missile_mgrs.clear()
			break
		distinct_missile_mgrs[mm.get_instance_id()] = mm
		distinct_cannon_mgrs[cm.get_instance_id()] = cm
	_check(distinct_missile_mgrs.size() == 10 and distinct_cannon_mgrs.size() == 10, "each aircraft owns a distinct missile manager and cannon manager")
	var b2 := blue[1] as Node2D
	var r2 := red[1] as Node2D
	var r3 := red[2] as Node2D
	var r4 := red[3] as Node2D
	var r5 := red[4] as Node2D
	var player_missile_mgr: Node = missile_by_unit["blue_1"]
	var b2_missile_mgr: Node = missile_by_unit["blue_2"]
	var r2_missile_mgr: Node = missile_by_unit["red_2"]
	var missiles_before: Array = []
	for raw in units:
		missiles_before.append(int(raw.get("missile_count")))
	# AI manager refuses a same-team override: no ammo loss, no missile.
	var friendly_fire_refused: bool = not bool(b2_missile_mgr.call("try_fire_ai", b2))
	_check(friendly_fire_refused and int(b2.get("missile_count")) == int(missiles_before[1]), "AI missile launcher refuses a same-team target without consuming ammo")
	var fired_blue: bool = bool(player_missile_mgr.call("try_fire_ai", r3))
	_check(fired_blue and int(player.get("missile_count")) == int(missiles_before[0]) - 1, "player missile launch consumes only BLUE 1's stock")
	_check(int(b2.get("missile_count")) == int(missiles_before[1]), "BLUE 1's missile stock is independent of wingmen")
	var fired_red: bool = bool(r2_missile_mgr.call("try_fire_ai", player))
	_check(fired_red and int(r2.get("missile_count")) == int(missiles_before[6]) - 1, "RED 2 missile launch consumes only RED 2's stock")
	var blue_msl: Array = player_missile_mgr.call("get_alive_missiles")
	var red_msl: Array = r2_missile_mgr.call("get_alive_missiles")
	_check(blue_msl.size() == 1 and red_msl.size() == 1 and str(blue_msl[0].get("_team_id")) == "blue" and blue_msl[0].get("_target") == r3, "blue missile carries team blue and its red target")
	_check(str(red_msl[0].get("_team_id")) == "red" and red_msl[0].get("_target") == player, "red missile carries team red and its blue target")
	# Clean the test missiles immediately so they cannot alter later state.
	for pair in [[player_missile_mgr, blue_msl], [r2_missile_mgr, red_msl]]:
		for m in pair[1]:
			if is_instance_valid(m):
				m.free()
		(pair[0] as Node).set("_missiles", [])

	# Cannon: per-unit trigger + no friendly hit + hostile hit.
	var player_cannon: Node = cannon_by_unit["blue_1"]
	var b2_cannon: Node = cannon_by_unit["blue_2"]
	var r1_cannon: Node = cannon_by_unit["red_1"]
	var p_ammo := int(player_cannon.call("get_ammo"))
	var b2_ammo := int(b2_cannon.call("get_ammo"))
	var r1_ammo := int(r1_cannon.call("get_ammo"))
	var fired_cannon: bool = bool(player_cannon.call("fire_one_shot"))
	_check(fired_cannon and int(player_cannon.call("get_ammo")) == p_ammo - 1 and int(b2_cannon.call("get_ammo")) == b2_ammo and int(r1_cannon.call("get_ammo")) == r1_ammo, "player cannon consumes only its own ammo")
	# Craft a player bullet passing exactly through BLUE 2: friendly-fire is off.
	var b2_hp_before: float = float(b2.call("get_hit_points_remaining"))
	var bullets: Array = player_cannon.get("_bullets")
	bullets.append({"position": b2.global_position - Vector2(100.0, 0.0), "velocity": Vector2(30000.0, 0.0), "age": 0.0, "lifetime": 3.0})
	player_cannon.call("_update_bullets", 1.0 / 60.0)
	_check(is_equal_approx(float(b2.call("get_hit_points_remaining")), b2_hp_before), "a player cannon bullet passing through BLUE 2 deals no friendly damage")
	player_cannon.call("clear_bullets")
	# A red cannon bullet through the same BLUE 2 must hit.
	var red_bullets: Array = r1_cannon.get("_bullets")
	red_bullets.append({"position": b2.global_position - Vector2(100.0, 0.0), "velocity": Vector2(30000.0, 0.0), "age": 0.0, "lifetime": 3.0})
	r1_cannon.call("_update_bullets", 1.0 / 60.0)
	_check(float(b2.call("get_hit_points_remaining")) < b2_hp_before, "a hostile cannon bullet hitting BLUE 2 applies damage")
	r1_cannon.call("clear_bullets")

	# Kill queue: color-team data, queue duration and ordering.
	var b3 := blue[2] as Node2D
	var b4 := blue[3] as Node2D
	var victim5_name := str(GameConfig.get_aircraft(str(r5.get("aircraft_id"))).get("display_name", ""))
	var b2_name := str(GameConfig.get_aircraft(str(b2.get("aircraft_id"))).get("display_name", ""))
	r5.call("take_hit", str(b2.get("unit_id")), str(b2.get("aircraft_id")))
	await process_frame
	var q: Array = hud.get("_kill_queue")
	_check(q.size() == 1 and q[0]["killer"] == b2_name and q[0]["killer_team"] == "blue" and q[0]["victim"] == victim5_name and q[0]["victim_team"] == "red", "first kill is queued with killer/victim models and team colors")
	_check(int(controller.call("get_team_alive_counts")["red"]) == 4, "team count drops immediately after a red death")
	await _ui_frames(130)
	_check(hud.call("get_pending_kill_count") == 0, "a kill line disappears after about 2 seconds")
	var victim4_name := str(GameConfig.get_aircraft(str(r4.get("aircraft_id"))).get("display_name", ""))
	var victim3_name := str(GameConfig.get_aircraft(str(r3.get("aircraft_id"))).get("display_name", ""))
	r4.call("take_hit", str(b3.get("unit_id")), str(b3.get("aircraft_id")))
	r3.call("take_hit", str(b4.get("unit_id")), str(b4.get("aircraft_id")))
	await process_frame
	q = hud.get("_kill_queue")
	_check(q.size() == 2 and q[0]["victim"] == victim4_name and q[1]["victim"] == victim3_name, "two quick kills queue in order without overwriting")
	await _ui_frames(130)
	q = hud.get("_kill_queue")
	_check(q.size() == 1 and q[0]["victim"] == victim3_name, "the second queued kill line appears after the first finishes")

	# Player death -> spectator / V cycle / no SPLASHED menu.
	var death_menu := scene.get_node("DeathMenu") as Control
	var camera := world.get_node("Camera2D") as Camera2D
	player.call("take_hit", str(red[0].get("unit_id")), str(red[0].get("aircraft_id")))
	await process_frame
	_check(controller.get("_player_dead") and not bool(death_menu.visible) and not paused, "human death starts spectator flow without the old SPLASHED menu or pause")
	_check(controller.get("_spectator_unit") == b2, "camera auto-follows the first alive wingman (BLUE 2)")
	_check(camera.get("_target") == b2, "the inertial camera is retargeted to the spectated wingman")
	_check(controller.call("get_spectating_text") == ["YOU WERE SHOT DOWN", "SPECTATING BLUE 2"], "spectator text names YOU WERE SHOT DOWN / SPECTATING BLUE 2")
	_check(not scene.get_node("FlightReadout").visible and not scene.get_node("RadarReadoutHud").visible and not world.get_node("CannonReticleHud").visible, "personal flight/weapon HUD hides while spectating")
	var v_event := InputEventKey.new()
	v_event.keycode = KEY_V
	v_event.physical_keycode = KEY_V
	v_event.pressed = true
	controller.call("_unhandled_input", v_event)
	_check(controller.get("_spectator_unit") == b3 and controller.call("get_spectating_text")[1] == "SPECTATING BLUE 3", "V cycles among surviving blue wingmen")
	# Kill all remaining red via blue shooters: victory despite dead player.
	red[0].call("take_hit", str(b2.get("unit_id")), str(b2.get("aircraft_id")))
	red[1].call("take_hit", str(b3.get("unit_id")), str(b3.get("aircraft_id")))
	await process_frame
	_check(bool(controller.get("_result_locked")) and bool(controller.get("_result_victory")), "red team wiped -> outcome locks VICTORY even though the player is dead")
	await _ui_frames(560)
	_check(not bool(controller.get("_result_shown")), "VICTORY is not shown before the 10 second wait finishes")
	await _ui_frames(70)
	var overlay := scene.get_node("SquadResultOverlay")
	_check(bool(controller.get("_result_shown")) and bool(overlay.call("is_open")) and paused, "after 10 seconds the VICTORY overlay opens and pauses")
	_check(str(overlay.call("_title")) == "VICTORY", "result overlay title is VICTORY")
	_check(overlay.get("_labels") == ["REMATCH", "MAIN MENU"], "victory overlay offers REMATCH / MAIN MENU")

	# Leave the paused victory scene and verify the defeat / simultaneous-wipe branch.
	paused = false
	scene.queue_free()
	await _ui_frames(2)
	var lose_scene := await _new_scene(20261232)
	var lose_controller: Node = lose_scene.get_node("SquadBattleController")
	var lose_blue: Array = lose_controller.get("_blue")
	var lose_red: Array = lose_controller.get("_red")
	for i in [1, 2, 3, 4]:
		lose_blue[i].call("take_hit", str(lose_red[0].get("unit_id")), str(lose_red[0].get("aircraft_id")))
	lose_blue[0].call("take_hit", str(lose_red[0].get("unit_id")), str(lose_red[0].get("aircraft_id")))
	await process_frame
	_check(bool(lose_controller.get("_result_locked")) and not bool(lose_controller.get("_result_victory")), "all blue dead -> DEFEAT outcome")
	_check(not bool(lose_scene.get_node("DeathMenu").visible), "team defeat does not fall back to the old SPLASHED menu")
	paused = false
	lose_scene.queue_free()
	await _ui_frames(2)
	var tie_scene := await _new_scene(20261233)
	var tie_controller: Node = tie_scene.get_node("SquadBattleController")
	for raw in tie_controller.get("_units"):
		(raw as Node2D).set("alive", false)
	tie_controller.call("_evaluate_outcome")
	_check(bool(tie_controller.get("_result_locked")) and not bool(tie_controller.get("_result_victory")), "same-frame total wipe resolves to DEFEAT (no third result)")
	paused = false
	tie_scene.queue_free()
	await _ui_frames(2)

	# Uncredited destruction (boundary / deep stall) shares the same feed FIFO.
	var crash_scene := await _new_scene(20261234)
	var crash_controller: Node = crash_scene.get_node("SquadBattleController")
	var crash_blue: Array = crash_controller.get("_blue")
	var crash_red: Array = crash_controller.get("_red")
	var crash_hud: Control = crash_scene.get_node("SquadHud")
	var crash_audio: Node = crash_scene.get_node("BattleAudio")
	var explosion_player: AudioStreamPlayer = crash_audio.get("_explosion_player")
	var crash_notice: Control = crash_scene.get_node("DestroyedTargetNotice")
	var crash_unit := crash_red[0] as Node2D
	var crash_name := str(GameConfig.get_aircraft(str(crash_unit.get("aircraft_id"))).get("display_name", ""))
	_check(not explosion_player.playing and not crash_notice.visible, "5v5 starts with silent explosions and no Target Destroyed notice")
	crash_unit.call("destroy_aircraft")
	await process_frame
	var crash_queue: Array = crash_hud.get("_kill_queue")
	_check(crash_queue.size() == 1 and str(crash_queue[0].get("kind", "")) == "crash" and str(crash_queue[0].get("victim", "")) == crash_name and str(crash_queue[0].get("victim_team", "")) == "red" and str(crash_queue[0].get("killer", "x")).is_empty(), "uncredited boundary/deep-stall death queues a team-colored 'model crashed' line")
	_check(not explosion_player.playing, "a cloned 5v5 aircraft beyond 5 km keeps the explosion silent (distance attenuated)")
	_check(not crash_notice.visible, "a crash with no player kill does not show Target Destroyed")
	explosion_player.stop()
	var next_victim := crash_red[1] as Node2D
	var next_victim_name := str(GameConfig.get_aircraft(str(next_victim.get("aircraft_id"))).get("display_name", ""))
	next_victim.call("take_hit", str(crash_blue[1].get("unit_id")), str(crash_blue[1].get("aircraft_id")))
	await process_frame
	crash_queue = crash_hud.get("_kill_queue")
	_check(crash_queue.size() == 2 and str(crash_queue[0].get("kind", "")) == "crash" and str(crash_queue[1].get("kind", "")) == "kill" and str(crash_queue[1].get("victim", "")) == next_victim_name, "crashes and credited kills append to the same FIFO in event order")
	_check(not crash_notice.visible, "a wingman's kill does not show the player's Target Destroyed notice")
	_check(not explosion_player.playing, "the far wingman kill also has no explosion audio beyond the hearing distance")
	var teammate := crash_blue[4] as Node2D
	# Place the teammate 2.5 km from the player to verify positional falloff.
	teammate.global_position = (crash_blue[0] as Node2D).global_position + Vector2(250.0, 0.0)
	teammate.call("destroy_aircraft")
	await process_frame
	var half_gain_db: float = float(crash_audio.get("explosion_volume_db")) + linear_to_db(0.5)
	_check(explosion_player.playing and absf(explosion_player.volume_db - half_gain_db) < 0.01, "a teammate dying 2.5 km away plays the explosion at the distance-attenuated half-gain level")
	_check(not crash_notice.visible, "a teammate crash does not show Target Destroyed")
	explosion_player.stop()
	var player_kill := crash_red[2] as Node2D
	player_kill.call("take_hit", str(crash_blue[0].get("unit_id")), str(crash_blue[0].get("aircraft_id")))
	await process_frame
	_check(crash_notice.visible and float(crash_notice.call("get_fade_alpha")) > 0.9, "a player kill shows the restored Target Destroyed notice")
	paused = false
	crash_scene.queue_free()
	await _ui_frames(2)
	print("5V5 RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
