extends Node

## Formal local 5 VS 5 runtime: BLUE 1 (human PlayerFighter) + 4 AI wingmen
## against 5 red AI. This is an additive path for GameConfig.five_v_five_mode;
## it does not alter the scene-authored 1v1 flow. All ten aircraft are
## independent units with their own weapons, radar, counters and AI state.
##
## MatchController pre-rolls the roster/difficulties/spawn line before the two
## scene-authored fighters _ready. This node clones the other eight, mounts
## per-unit systems and owns the team HUD, spectator camera and 10 s result.

const TEAM_SIZE := 5
const BLUE := "blue"
const RED := "red"
const RESULT_DELAY_SECONDS := 10.0
const SPAWN_X_KM := {"blue": 10.0, "red": 90.0}
const ROW_OFFSETS_KM := [-24.0, -12.0, 0.0, 12.0, 24.0]
const BLUE_OFFSETS_KM := [0.0, -24.0, -12.0, 12.0, 24.0]
const ROLL_WEIGHTS := [15, 35, 35, 15]
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"

const MISSILE_MANAGER_SCRIPT := preload("res://scripts/missile_manager.gd")
const CANNON_MANAGER_SCRIPT := preload("res://scripts/cannon_manager.gd")
const RADAR_SYSTEM_SCRIPT := preload("res://scripts/radar_system.gd")
const RADAR_MARKS_SCRIPT := preload("res://scripts/radar_marks_world.gd")
const RADAR_READOUT_SCRIPT := preload("res://scripts/radar_readout_hud.gd")
const RADAR_RWR_SCRIPT := preload("res://scripts/radar_rwr_hud.gd")
const SQUAD_HUD_SCRIPT := preload("res://scripts/squad_hud.gd")
const RESULT_OVERLAY_SCRIPT := preload("res://scripts/pvp_overlay.gd")

var blue_aircraft_ids: Array = []
var red_aircraft_ids: Array = []
var ai_difficulties: Array = []
var spawn_y_km: float = 50.0

var _world: Node2D
var _player: Node2D
var _camera: Camera2D
var _chaff: Node
var _battle_feedback: Node
var _battle_audio: Node
var _units: Array[Node2D] = []
var _blue: Array[Node2D] = []
var _red: Array[Node2D] = []
var _radars: Dictionary = {}
var _missile_by_unit: Dictionary = {}
var _cannon_by_unit: Dictionary = {}
var _chaff_key_by_unit: Dictionary = {}
var _blue_missile_managers: Array = []
var _red_missile_managers: Array = []
var _blue_cannon_managers: Array = []
var _red_cannon_managers: Array = []
var _player_radar: Node
var _radar_marks_world: Node
var _radar_rwr_hud: Node
var _radar_readout: Control
var _squad_hud: Control
var _result_overlay: Control
var _result_locked: bool = false
var _result_victory: bool = false
var _result_elapsed: float = 0.0
var _result_shown: bool = false
var _outcome_check_pending: bool = false
var _player_dead: bool = false
var _spectator_unit: Node2D
var _spectator_index: int = -1
var _menu_action_pending: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var parent := get_parent()
	_world = parent.get_node_or_null("BattleView/BattleViewport/World") as Node2D
	_player = _world.get_node_or_null("PlayerFighter") as Node2D if _world != null else null
	_camera = _world.get_node_or_null("Camera2D") as Camera2D if _world != null else null
	_chaff = _world.get_node_or_null("ChaffField") if _world != null else null
	_battle_feedback = parent.get_node_or_null("BattleFeedback")
	_battle_audio = parent.get_node_or_null("BattleAudio")
	if _world == null or _player == null or _camera == null or _battle_feedback == null:
		push_error("SquadBattleController: missing battle world/player/camera/feedback")
		return
	_spawn_team()
	_assign_unit_identities()
	_register_chaff()
	_create_radars()
	_create_weapon_systems()
	_attach_ai()
	_setup_player_hud()
	_connect_destruction()
	_create_result_overlay()
	_hide_legacy_hud()


## ---------------------------------------------------------------------------
## Unit construction / identity
## ---------------------------------------------------------------------------

func _make_ai_clone(unit_name: String, aircraft_id: String) -> Node2D:
	var base_enemy := _world.get_node_or_null("EnemyFighter") as Node2D
	var clone := base_enemy.duplicate() as Node2D
	clone.name = unit_name
	clone.set("ai_enabled", false)
	clone.set("ai_controlled", true)
	clone.set("aircraft_id", aircraft_id)
	clone.set("player_path", NodePath("../PlayerFighter"))
	clone.set("speed_kmh", 700.0)
	clone.set("throttle_percent", 90.0)
	clone.set("afterburner", false)
	clone.set("debug_loadout_hotkeys", false)
	clone.set("ai_difficulty_index", 1)
	_world.add_child(clone)
	return clone


func _spawn_team() -> void:
	var base_enemy := _world.get_node_or_null("EnemyFighter") as Node2D
	_blue = [_player]
	for i in range(1, TEAM_SIZE):
		_blue.append(_make_ai_clone("Blue%d" % (i + 1), str(blue_aircraft_ids[i])))
	_red = [base_enemy]
	for i in range(1, TEAM_SIZE):
		_red.append(_make_ai_clone("Red%d" % (i + 1), str(red_aircraft_ids[i])))
	_units = []
	_units.append_array(_blue)
	_units.append_array(_red)
	var center_px := GameUnits.km_to_world_pixels(spawn_y_km)
	for i in range(TEAM_SIZE):
		var blue_pos := Vector2(
			GameUnits.km_to_world_pixels(float(SPAWN_X_KM[BLUE])),
			center_px + GameUnits.km_to_world_pixels(float(BLUE_OFFSETS_KM[i]))
		)
		_blue[i].position = blue_pos
		_blue[i].rotation = _rotation_facing_center(blue_pos)
		var red_pos := Vector2(
			GameUnits.km_to_world_pixels(float(SPAWN_X_KM[RED])),
			center_px + GameUnits.km_to_world_pixels(float(ROW_OFFSETS_KM[i]))
		)
		_red[i].position = red_pos
		_red[i].rotation = _rotation_facing_center(red_pos)
	# Re-assert the scene-authored pair's positions after all clones were added.
	_blue[0].position = Vector2(GameUnits.km_to_world_pixels(float(SPAWN_X_KM[BLUE])), center_px)
	_blue[0].rotation = _rotation_facing_center(_blue[0].position)
	_red[0].position = Vector2(
		GameUnits.km_to_world_pixels(float(SPAWN_X_KM[RED])),
		center_px + GameUnits.km_to_world_pixels(float(ROW_OFFSETS_KM[0]))
	)
	_red[0].rotation = _rotation_facing_center(_red[0].position)


func _assign_unit_identities() -> void:
	for i in range(TEAM_SIZE):
		var blue := _blue[i]
		blue.set("team_id", BLUE)
		blue.set("unit_id", "blue_%d" % (i + 1))
		blue.set("callsign", "BLUE %d" % (i + 1))
		var red := _red[i]
		red.set("team_id", RED)
		red.set("unit_id", "red_%d" % (i + 1))
		red.set("callsign", "RED %d" % (i + 1))


func _rotation_facing_center(from_position: Vector2) -> float:
	var direction: Vector2 = GameUnits.MAP_CENTER - from_position
	if direction.length_squared() <= 0.000001:
		return 0.0
	direction = direction.normalized()
	return direction.angle() + PI * 0.5


func _team_of(unit: Node2D) -> String:
	return str(unit.get("team_id")) if unit != null else ""


func _team_units(team: String) -> Array[Node2D]:
	return _blue if team == BLUE else _red


func _unit_index(unit: Node2D) -> int:
	var team_units := _team_units(_team_of(unit))
	return team_units.find(unit)


func _chaff_key(unit: Node2D) -> String:
	return "player" if unit == _player else str(unit.get("unit_id"))


func _find_unit_by_id(unit_id: String) -> Node2D:
	for unit in _units:
		if is_instance_valid(unit) and str(unit.get("unit_id")) == unit_id:
			return unit
	return null


func _nearest_living(from_unit: Node2D, candidates: Array) -> Node2D:
	var best: Node2D = null
	var best_distance := INF
	for raw_candidate in candidates:
		var candidate := raw_candidate as Node2D
		if candidate == null or not is_instance_valid(candidate) or not bool(candidate.get("alive")):
			continue
		if candidate == from_unit:
			continue
		var distance := from_unit.global_position.distance_squared_to(candidate.global_position)
		if distance < best_distance:
			best_distance = distance
			best = candidate
	return best


func _display_name(unit: Node2D) -> String:
	if unit == null:
		return ""
	var aircraft_id := str(unit.get("aircraft_id"))
	var cfg := GameConfig.get_aircraft(aircraft_id)
	var display_name := str(cfg.get("display_name", ""))
	return display_name if not display_name.is_empty() else aircraft_id


## ---------------------------------------------------------------------------
## Independent systems per unit
## ---------------------------------------------------------------------------

func _register_chaff() -> void:
	for unit in _units:
		var key := _chaff_key(unit)
		_chaff_key_by_unit[int(unit.get_instance_id())] = key
		if _chaff != null and _chaff.has_method("register_aircraft"):
			_chaff.call("register_aircraft", key, unit)


func _create_radars() -> void:
	_radars.clear()
	_player_radar = null
	for blue in _blue:
		var blue_radar := _make_radar(blue, _red, blue == _player)
		if blue == _player:
			_player_radar = blue_radar
	for red in _red:
		_make_radar(red, _blue, false)
	if _player_radar == null:
		push_error("SquadBattleController: player radar was not created")


func _make_radar(unit: Node2D, opponents: Array, accepts_input: bool) -> Node:
	var radar := RADAR_SYSTEM_SCRIPT.new()
	radar.name = "SquadRadar_" + str(unit.get("unit_id"))
	radar.set("player_path", NodePath("../" + str(unit.name)))
	radar.set("accept_input", accepts_input)
	radar.set("auto_lock_when_tracked", false)
	_world.add_child(radar)
	radar.call("set_targets", opponents)
	_radars[str(unit.get("unit_id"))] = radar
	return radar


func _create_weapon_systems() -> void:
	_missile_by_unit.clear()
	_cannon_by_unit.clear()
	_blue_missile_managers = []
	_red_missile_managers = []
	_blue_cannon_managers = []
	_red_cannon_managers = []
	# Scene-authored human systems already exist; reuse them so the 1v1 HUD
	# wiring (readout, shake, audio) keeps reading the real player systems.
	var player_missile := _world.get_node_or_null("MissileManager")
	var player_cannon := _world.get_node_or_null("CannonManager")
	_missile_by_unit["blue_1"] = player_missile
	_cannon_by_unit["blue_1"] = player_cannon
	_blue_missile_managers.append(player_missile)
	_blue_cannon_managers.append(player_cannon)
	if player_missile != null:
		player_missile.call("use_new_radar", _player_radar)
	if player_cannon != null:
		player_cannon.call("set_targets", _red)
	for team in [BLUE, RED]:
		var team_units := _team_units(team)
		var opponents := _team_units(RED if team == BLUE else BLUE)
		for i in range(TEAM_SIZE):
			var unit := team_units[i]
			var unit_id := str(unit.get("unit_id"))
			if unit == _player:
				continue
			var radar := _radars[unit_id] as Node
			var representative := opponents[0] as Node2D
			var missile_manager := MISSILE_MANAGER_SCRIPT.new()
			missile_manager.name = "SquadMissile_" + unit_id
			missile_manager.set("player_path", NodePath("../" + str(unit.name)))
			missile_manager.set("tracker_path", NodePath("../" + str(radar.name)))
			missile_manager.set("enemy_path", NodePath("../" + str(representative.name)))
			missile_manager.set("particle_field_path", NodePath("../ParticleField"))
			missile_manager.set("weapon_state_path", NodePath(""))
			missile_manager.set("chaff_field_path", NodePath("../ChaffField"))
			_world.add_child(missile_manager)
			missile_manager.call("use_new_radar", radar)
			var cannon_manager := CANNON_MANAGER_SCRIPT.new()
			cannon_manager.name = "SquadCannon_" + unit_id
			cannon_manager.set("player_path", NodePath("../" + str(unit.name)))
			cannon_manager.set("enemy_path", NodePath("../" + str(representative.name)))
			cannon_manager.set("weapon_state_path", NodePath(""))
			cannon_manager.set("aircraft_id", str(unit.get("aircraft_id")))
			_world.add_child(cannon_manager)
			cannon_manager.call("set_targets", opponents)
			cannon_manager.set_process_unhandled_input(false)
			_missile_by_unit[unit_id] = missile_manager
			_cannon_by_unit[unit_id] = cannon_manager
			if team == BLUE:
				_blue_missile_managers.append(missile_manager)
				_blue_cannon_managers.append(cannon_manager)
			else:
				_red_missile_managers.append(missile_manager)
				_red_cannon_managers.append(cannon_manager)


func _ai_options(unit: Node2D) -> Dictionary:
	var team := _team_of(unit)
	var opponents := _team_units(RED if team == BLUE else BLUE)
	var opponent_missiles := _red_missile_managers if team == BLUE else _blue_missile_managers
	var unit_id := str(unit.get("unit_id"))
	var first_incoming = opponent_missiles[0] if not opponent_missiles.is_empty() else null
	return {
		"team_id": team,
		"squad_mode": true,
		"use_new_ai": true,
		"new_radar": _radars.get(unit_id),
		"own_missiles": _missile_by_unit.get(unit_id),
		"own_cannon": _cannon_by_unit.get(unit_id),
		"incoming_missiles": first_incoming,
		"incoming_missiles_list": opponent_missiles.duplicate(),
		"chaff": _chaff,
		"chaff_owner": _chaff_key(unit),
		"chaff_deploy_method": "try_deploy_owner",
	}


func _attach_ai() -> void:
	# MatchController's weighted difficulty order: [blue2,blue3,blue4,blue5,
	# red1..red5].
	for i in range(1, TEAM_SIZE):
		var blue := _blue[i]
		blue.set("ai_difficulty_index", int(ai_difficulties[i - 1]))
		blue.call("set_radar_target", _nearest_living(blue, _red))
		blue.call("attach_ai_controller", _ai_options(blue), "SquadAI")
	for i in range(TEAM_SIZE):
		var red := _red[i]
		red.set("ai_difficulty_index", int(ai_difficulties[4 + i]))
		red.call("set_radar_target", _nearest_living(red, _blue))
		red.call("attach_ai_controller", _ai_options(red), "SquadAI")


## ---------------------------------------------------------------------------
## Player HUD / minimap / legacy cleanup
## ---------------------------------------------------------------------------

func _add_overlay(overlay: Control) -> void:
	var parent := get_parent()
	parent.add_child(overlay)
	var touch := parent.get_node_or_null("TouchControls") as Control
	if touch != null:
		parent.move_child(overlay, touch.get_index())


func _setup_player_hud() -> void:
	var parent := get_parent()
	var minimap := parent.get_node_or_null("Minimap")
	if minimap != null:
		if minimap.has_method("set_graded_radar"):
			minimap.call("set_graded_radar", _player_radar)
		if minimap.has_method("set_friendly_units"):
			minimap.call("set_friendly_units", _blue)
		if minimap.has_method("set_friendly_missile_managers"):
			minimap.call("set_friendly_missile_managers", _blue_missile_managers)
	# Player world marks (radar targets only; never wingmen).
	_radar_marks_world = RADAR_MARKS_SCRIPT.new()
	_radar_marks_world.name = "RadarMarksWorld"
	_radar_marks_world.set("player_path", NodePath("../PlayerFighter"))
	_radar_marks_world.set("radar_system_path", NodePath("../" + str(_player_radar.name)))
	_radar_marks_world.set("z_index", 10)
	_world.add_child(_radar_marks_world)
	# Multi-source RWR: red radars + all red missile launchers.
	var sources: Array = []
	for red in _red:
		var radar: Node = _radars.get(str(red.get("unit_id")))
		if radar != null:
			sources.append({"radar": radar, "emitter": red})
	_radar_rwr_hud = RADAR_RWR_SCRIPT.new()
	_radar_rwr_hud.name = "RadarRwrHud"
	_radar_rwr_hud.set("player_path", NodePath("../PlayerFighter"))
	_radar_rwr_hud.set("missile_manager_path", NodePath("../EnemyMissileManager"))
	_radar_rwr_hud.set("z_index", 10)
	_world.add_child(_radar_rwr_hud)
	_radar_rwr_hud.call("set_sources", sources)
	_radar_rwr_hud.call("set_missile_managers", _red_missile_managers)
	if _battle_audio != null and _battle_audio.has_method("attach_rwr_audio_source"):
		_battle_audio.call("attach_rwr_audio_source", _radar_rwr_hud)
	# New radar target readout for the human (same visual language as RADAR TEST).
	_radar_readout = RADAR_READOUT_SCRIPT.new()
	_radar_readout.name = "RadarReadoutHud"
	_radar_readout.set("player_path", NodePath("../BattleView/BattleViewport/World/PlayerFighter"))
	_radar_readout.set("radar_system_path", NodePath("../BattleView/BattleViewport/World/" + str(_player_radar.name)))
	_add_overlay(_radar_readout)
	# 5v5 team bars + queued kill lines.
	_squad_hud = SQUAD_HUD_SCRIPT.new()
	_squad_hud.name = "SquadHud"
	_add_overlay(_squad_hud)
	_squad_hud.call("setup", self)


func _hide_node(node_name: String, under_parent: bool = false) -> void:
	var parent := get_parent() if under_parent else _world
	if parent == null:
		return
	var node := parent.get_node_or_null(node_name) as CanvasItem
	if node != null:
		node.visible = false
		node.set_process(false)


func _hide_legacy_hud() -> void:
	# New radar/RWR UI replaces these 1v1 widgets in this mode only.
	_hide_node("LockHud", true)
	_hide_node("LockBearing")
	_hide_node("RwrHud")
	_hide_node("EnemyMissileReadout", true)
	# Old 1v1 launchers are never driven by the squad AI, but their input
	# listeners must not react to debug keys in a formal 5v5 match.
	var old_enemy_missiles := _world.get_node_or_null("EnemyMissileManager") as Node
	if old_enemy_missiles != null:
		old_enemy_missiles.set_process_unhandled_input(false)
		old_enemy_missiles.set_process(false)
	var old_enemy_cannon := _world.get_node_or_null("EnemyCannonManager") as Node
	if old_enemy_cannon != null:
		old_enemy_cannon.set_process_unhandled_input(false)
		old_enemy_cannon.set_process(false)


func _connect_destruction() -> void:
	for unit in _units:
		if unit.has_signal("destroyed"):
			unit.connect("destroyed", Callable(self, "_on_unit_destroyed").bind(unit))


func _create_result_overlay() -> void:
	var parent := get_parent()
	_result_overlay = RESULT_OVERLAY_SCRIPT.new()
	_result_overlay.name = "SquadResultOverlay"
	parent.add_child(_result_overlay)
	_result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_overlay.connect("restart_requested", Callable(self, "_on_rematch_requested"))
	_result_overlay.connect("rematch_requested", Callable(self, "_on_rematch_requested"))
	_result_overlay.connect("main_menu_requested", Callable(self, "_on_main_menu_requested"))


## ---------------------------------------------------------------------------
## Match state, kill queue, spectator, result
## ---------------------------------------------------------------------------

func get_team_alive_counts() -> Dictionary:
	var blue_alive := 0
	var red_alive := 0
	for unit in _blue:
		if is_instance_valid(unit) and bool(unit.get("alive")):
			blue_alive += 1
	for unit in _red:
		if is_instance_valid(unit) and bool(unit.get("alive")):
			red_alive += 1
	return {"blue": blue_alive, "red": red_alive}


func get_spectating_text() -> Array[String]:
	if not _player_dead:
		return []
	if _spectator_unit == null or not is_instance_valid(_spectator_unit):
		return ["YOU WERE SHOT DOWN"]
	var index := _unit_index(_spectator_unit) + 1
	return ["YOU WERE SHOT DOWN", "SPECTATING BLUE %d" % index]


func _on_unit_destroyed(world_position: Vector2, unit: Node2D) -> void:
	if _battle_feedback != null and _battle_feedback.has_method("play_aircraft_destruction"):
		_battle_feedback.call("play_aircraft_destruction", world_position)
	var killer_id := str(unit.get("last_killer_unit_id"))
	var killer: Node2D = null
	if not killer_id.is_empty():
		killer = _find_unit_by_id(killer_id)
	if killer != null:
		if _squad_hud != null:
			_squad_hud.call(
				"queue_kill",
				_display_name(killer),
				_team_of(killer),
				_display_name(unit),
				_team_of(unit)
			)
	elif _squad_hud != null:
		_squad_hud.call("queue_crash", _display_name(unit), _team_of(unit))
	if _battle_audio != null and _battle_audio.has_method("play_aircraft_explosion"):
		_battle_audio.call("play_aircraft_explosion", world_position)
	if killer == _player and _team_of(unit) != _team_of(_player) and _battle_feedback != null:
		if _battle_feedback.has_method("show_target_destroyed_notice"):
			_battle_feedback.call("show_target_destroyed_notice")
	if unit == _player:
		_enter_spectator()
	elif _player_dead and unit == _spectator_unit:
		_select_next_spectator()
	if not _result_locked:
		_schedule_outcome_check()


func _schedule_outcome_check() -> void:
	if _result_locked or _outcome_check_pending:
		return
	_outcome_check_pending = true
	call_deferred("_evaluate_outcome")


func _evaluate_outcome() -> void:
	_outcome_check_pending = false
	if _result_locked:
		return
	var counts := get_team_alive_counts()
	var blue_alive := int(counts["blue"])
	var red_alive := int(counts["red"])
	if blue_alive == 0 and red_alive == 0:
		_lock_result(false)  # simultaneous wipe: only VICTORY/DEFEAT allowed → DEFEAT
	elif red_alive == 0:
		_lock_result(true)
	elif blue_alive == 0:
		_lock_result(false)


func _lock_result(victory: bool) -> void:
	if _result_locked:
		return
	_result_locked = true
	_result_victory = victory
	_result_elapsed = 0.0
	# Outcome is now fixed; stop further AI cannon requests so the 10 s wait
	# cannot add stray hits to a decided match. In-flight missiles still fly.
	for cannon in _cannon_by_unit.values():
		if cannon != null and is_instance_valid(cannon):
			cannon.call("set_ai_fire_requested", false)


func _process(delta: float) -> void:
	if not _result_locked or _result_shown or delta <= 0.0:
		return
	_result_elapsed += delta
	if _result_elapsed >= RESULT_DELAY_SECONDS:
		_show_result()


func _show_result() -> void:
	if _result_shown or _result_overlay == null:
		return
	_result_shown = true
	var parent := get_parent()
	var pause_menu := parent.get_node_or_null("PauseMenu") as Control
	if pause_menu != null:
		pause_menu.visible = false
		pause_menu.set_process_input(false)
	get_tree().paused = true
	_result_overlay.call("open_squad_result", _result_victory)


func _enter_spectator() -> void:
	if _player_dead:
		return
	_player_dead = true
	_set_personal_hud_visible(false)
	if _player_radar != null:
		_player_radar.call("set_targets", [])
	_select_next_spectator()


func _select_next_spectator() -> void:
	if not _player_dead:
		return
	var start_index := _unit_index(_spectator_unit) if _spectator_unit != null and is_instance_valid(_spectator_unit) else 0
	var chosen: Node2D = null
	for step in range(1, TEAM_SIZE):
		var index := (start_index + step) % TEAM_SIZE
		if index == 0:
			continue
		var candidate := _blue[index]
		if is_instance_valid(candidate) and bool(candidate.get("alive")):
			chosen = candidate
			break
	_spectator_unit = chosen
	_spectator_index = _unit_index(chosen) if chosen != null else -1
	if chosen != null and _camera.has_method("debug_follow"):
		_camera.call("debug_follow", chosen)


func _set_personal_hud_visible(shown: bool) -> void:
	var parent := get_parent()
	for node in [
		parent.get_node_or_null("FlightReadout") as CanvasItem,
		parent.get_node_or_null("GLoadReadout") as CanvasItem,
		parent.get_node_or_null("StallWarning") as CanvasItem,
		parent.get_node_or_null("BoundaryWarningHud") as CanvasItem,
		parent.get_node_or_null("RadarReadoutHud") as CanvasItem,
		parent.get_node_or_null("WeaponSwitchNotice") as CanvasItem,
		_world.get_node_or_null("CannonReticleHud") as CanvasItem,
		_world.get_node_or_null("RadarMarksWorld") as CanvasItem,
		_world.get_node_or_null("RadarRwrHud") as CanvasItem,
		_world.get_node_or_null("RadarRangeIndicator") as CanvasItem,
	]:
		if node != null and is_instance_valid(node):
			node.visible = shown


func _unhandled_input(event: InputEvent) -> void:
	if not _player_dead or get_tree() == null or get_tree().paused:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if key_event.keycode == KEY_V or key_event.physical_keycode == KEY_V:
			_select_next_spectator()
			get_viewport().set_input_as_handled()


func _on_rematch_requested() -> void:
	if _menu_action_pending:
		return
	_menu_action_pending = true
	call_deferred("_finish_rematch_request")


func _finish_rematch_request() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_main_menu_requested() -> void:
	if _menu_action_pending:
		return
	_menu_action_pending = true
	call_deferred("_finish_main_menu_request")


func _finish_main_menu_request() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
