extends Node

const RADAR_SYSTEM_SCRIPT := preload("res://scripts/radar_system.gd")

## Scripted enemy AI implementing design sections 8–12.
## It only produces control intentions for EnemyFighter's shared FlightController,
## fire requests for EnemyMissileManager/EnemyCannonManager, and ChaffField
## deployment calls. All monitoring values used for its decisions are its own
## sensor/warning/memory snapshot—not hidden missile energy or player resources.

enum BigState { SEARCH, MISSILE_ATTACK, MISSILE_DEFENSE, DOGFIGHT }
const STATE_NAMES := ["SEARCH", "MISSILE_ATTACK", "MISSILE_DEFENSE", "DOGFIGHT"]
const DIFFICULTY_NAMES := ["Arcade", "Realistic", "FullSim", "ExPower"]
const DELAY_MIN := [2.0, 1.5, 0.8, 0.4]
const DELAY_MAX := [3.0, 2.0, 1.2, 0.6]
const CYCLE_MIN := [1.2, 1.0, 0.7, 0.4]
const CYCLE_MAX := [1.5, 1.2, 1.0, 0.6]
const GUN_ERROR_DEG := [15.0, 12.0, 10.0, 6.0]
const APPROACH_WINDOW := 0.5
const APPROACH_DEADZONE_KM := 0.05
const GUNFIGHT_RANGE_KM := 3.0
const VISUAL_LOSS_SEARCH_SECONDS := 30.0
const GUN_BITE_DEG := 20.0
const GUN_FIRE_RANGE_KM := 2.5
const GUN_HEAT_STOP := 0.85
const GUN_HEAT_RESUME := 0.50
const THREE_NINE_ALIGN_DEG := 5.0
## Multi-target side-fly takes at most this many nearest tracked targets.
const SIDE_FLY_TARGET_LIMIT := 4
## Safety starts turning back before entering the 4 km boundary penalty band
## because a 180° turn can take longer than the 5 s countdown at high speed.
const BOUNDARY_LOOKAHEAD_SECONDS := 14.0

var enemy: Node2D
var player: Node2D
var _world: Node
var _player_tracker: Node
var _player_missiles: Node
var _enemy_missiles: Node
var _enemy_cannon: Node
var _chaff: Node
var _chaff_owner: String = "ai"
var _chaff_deploy_method: String = "try_deploy_ai"
var _enemy_radar: Node
## AI-owned multi-target radar (levels 1/2/4; no player cursor/input).
var _new_radar: Node
## True for formal Classic 1v1 (new radar/AI, promoted from Debug -> NEW
## CLASSIC) and for 5v5 via its setup option. A false flag keeps the original
## single-target FlightController radar + old AI rollback behavior.
var _use_new_ai: bool = false
## 5v5 identity and multi-launcher plumbing. Empty/false in legacy 1v1.
var _team_id: String = ""
var _squad_mode: bool = false
var _incoming_missile_managers: Array = []

var _difficulty: int = 1
var _rng := RandomNumberGenerator.new()
var _time: float = 0.0
var _aircraft_id: String = "f35a_current"
var _missile_id: String = "aim_120d"
var _aircraft_cfg: Dictionary = {}
var _missile_cfg: Dictionary = {}
var _gun_muzzle_speed_kmh: float = 3000.0

# Preferred range: a = seeker range, b = distance at speed 1000 from empty top.
var pref_a_km: float = 12.0
var pref_b_km: float = 18.0
var pref_low_km: float = 12.0
var pref_high_km: float = 18.0

# Player identification + precomputed defense references.
var _player_aircraft_known: bool = false
var _player_aircraft_id: String = ""
var _player_missile_id: String = ""
var _escape_distance_km: float = 0.0
var _safe_escape_seconds: float = 0.0

# Big state / debounce.
var state: int = BigState.SEARCH
var _pending_state: int = -1
var _pending_remaining: float = 0.0
var _defense_pending: bool = false
var _defense_pending_remaining: float = 0.0
var _last_info_signature: String = ""
var _safety_was_active: bool = false
var _gunfight_started: bool = false
## Multi-enemy gunfight (experimental AI): one missile quota per enemy per
## visual engagement, selected gun target = smallest lead-angle enemy <= 3 km.
var _gunfight_target: Node2D
var _gunfight_visual_ids: Dictionary = {}
var _gunfight_missile_used: Dictionary = {}
var _gun_target_id: int = 0
var _idle_side_fly_active: bool = false
var _idle_reselect_timer: float = 0.0
var _side_plan_ids: Array = []

# Sensors / memory.
var _visual_active: bool = false
var _visual_player_pos: Vector2 = Vector2.ZERO
var _visual_player_vel: Vector2 = Vector2.ZERO
var _was_own_lock: bool = false
var _own_lock: bool = false
var _own_lock_estimate: Dictionary = {}
## Once the AI has actually locked a target in this engagement it stays in
## MISSILE_ATTACK while re-acquiring after a temporary radar unlock; only the
## pre-first-lock search uses SEARCH.
var _engaged_once: bool = false
var _ghost_active: bool = false
var _ghost_age: float = 0.0
var _ghost_position: Vector2 = Vector2.ZERO
var _last_lock_position: Vector2 = Vector2.ZERO
var _white_warning: bool = false
var _last_warning_dir: Vector2 = Vector2.UP
var _last_known_position: Vector2 = Vector2.ZERO
var _has_last_known: bool = false
var _last_known_kind: String = "position" # position | warning
var _hint_timer: float = 0.0
var _red_warnings: Dictionary = {} # id -> {missile, onset, escape_preferred}
var _harmless_warning_ids: Dictionary = {}

# Own missiles & own approach binary trend.
var _missile_states: Dictionary = {} # id -> {effective, last_distance, target_id}
var _known_target_positions: Dictionary = {} # target instance id -> latest position (active or ghost)
var _target_model_memory: Dictionary = {} # target instance id -> aircraft_id (remembered once level >= 2)
var _eval_timer: float = 0.0
var _own_last_distance_km: float = -1.0
var _own_approach: bool = false

# Gun control / error state.
var _gun_engage_initialized: bool = false
var _gun_error_rad: float = 0.0
var _gun_error_shrink: float = 1.0
var _gun_correction_timer: float = 0.0
var _gun_bite_continuous: bool = false
var _gun_bite: bool = false
var _gun_last_lead_valid: bool = false
var _gun_heat_allowed: bool = true

# Standoff / control-distance / defense.
var _side_sign: float = 1.0
var _side_on_active: bool = false
var _control_distance_active: bool = false
var _defense_mode: String = "three_nine" # three_nine | escape
var _three_nine_heading_rad: float = 0.0
var _three_nine_has_heading: bool = false
var _three_nine_priority_id: int = 0
var _three_nine_error_shrink: float = 1.0
var _three_nine_correction_timer: float = 0.0
var _three_nine_error_rad: float = 0.0
var _chaff_round_active: bool = false
var _chaff_round_remaining: int = 0
var _chaff_release_timer: float = 0.0
var _chaff_interval_timer: float = 0.0

# Visual loss / terminal re-close.
var _last_visual_direction: Vector2 = Vector2.UP
var _last_visual_position: Vector2 = Vector2.ZERO
var _visual_lost_timer: float = 0.0
var _was_visual_last_tick: bool = false


func setup(enemy_node: Node2D, player_node: Node2D, side_options: Dictionary = {}) -> void:
	enemy = enemy_node
	player = player_node
	_world = enemy.get_parent()
	_team_id = ""
	_squad_mode = false
	_incoming_missile_managers = []
	if side_options.is_empty():
		# Legacy right-side role: the AI owns EnemyMissileManager/EnemyCannonManager
		# and treats MissileManager (player-owned missiles) as incoming threats.
		_player_missiles = _world.get_node_or_null("MissileManager")
		_enemy_missiles = _world.get_node_or_null("EnemyMissileManager")
		_enemy_cannon = _world.get_node_or_null("EnemyCannonManager")
		_chaff = _world.get_node_or_null("ChaffField")
		_chaff_owner = "ai"
		_chaff_deploy_method = "try_deploy_ai"
	else:
		# Symmetric side wiring: the same AI can also drive the left-side fighter
		# using that side's missile/cannon managers and chaff owner id.
		_player_missiles = side_options.get("incoming_missiles")
		_enemy_missiles = side_options.get("own_missiles")
		_enemy_cannon = side_options.get("own_cannon")
		_chaff = side_options.get("chaff")
		_chaff_owner = str(side_options.get("chaff_owner", "ai"))
		_chaff_deploy_method = str(side_options.get("chaff_deploy_method", "try_deploy_ai"))
		_team_id = str(side_options.get("team_id", ""))
		_squad_mode = bool(side_options.get("squad_mode", false))
		var incoming_list = side_options.get("incoming_missiles_list", [])
		if incoming_list is Array:
			_incoming_missile_managers = incoming_list.duplicate()
	_enemy_radar = enemy.get_node_or_null("Radar")
	if side_options.has("use_new_ai"):
		_use_new_ai = bool(side_options.get("use_new_ai", false))
	else:
		_use_new_ai = bool(GameConfig.new_mechanics_classic_mode)
	_new_radar = null
	if _use_new_ai:
		var provided_radar := side_options.get("new_radar") as Node
		if provided_radar != null and is_instance_valid(provided_radar):
			_new_radar = provided_radar
		else:
			_new_radar = _world.get_node_or_null("AIRadarSystem_" + str(enemy.name))
			if _new_radar == null:
				_new_radar = RADAR_SYSTEM_SCRIPT.new()
				_new_radar.name = "AIRadarSystem_" + str(enemy.name)
				_new_radar.set("player_path", NodePath("../" + str(enemy.name)))
				_new_radar.set("accept_input", false)
				# EnemyFighter._ready() creates the AI while the World is still setting
				# up its children; defer the radar node insertion.
				_world.add_child.call_deferred(_new_radar)
			var ai_targets: Array = []
			for child in _world.get_children():
				var aircraft := child as Node2D
				if aircraft == null or aircraft == enemy or not is_instance_valid(aircraft):
					continue
				if _team_id != "" and str(aircraft.get("team_id")) == _team_id:
					continue
				if aircraft.has_method("take_hit") and aircraft.has_method("get_velocity_vector_kmh"):
					ai_targets.append(aircraft)
			if not ai_targets.has(player):
				ai_targets.append(player)
			_new_radar.call("set_targets", ai_targets)
	if _enemy_missiles != null and _enemy_missiles.has_method("use_new_radar"):
		_enemy_missiles.call("use_new_radar", _new_radar)
	_difficulty = clampi(int(enemy.get("ai_difficulty_index")), 0, 3)
	var seed_value := int(enemy.get("ai_seed"))
	_rng = RandomNumberGenerator.new()
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	_aircraft_id = str(enemy.get("aircraft_id"))
	if _aircraft_id.is_empty():
		_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	_aircraft_cfg = GameConfig.get_aircraft(_aircraft_id)
	_missile_id = GameConfig.get_missile_id_for_aircraft(_aircraft_id)
	_missile_cfg = GameConfig.get_missile(_missile_id)
	var range_info := AIMath.compute_preferred_range(_aircraft_cfg, _missile_cfg)
	pref_a_km = float(range_info["a"])
	pref_b_km = float(range_info["b"])
	pref_low_km = float(range_info["low"])
	pref_high_km = float(range_info["high"])
	var gun: Dictionary = _aircraft_cfg.get("cannon", {})
	_gun_muzzle_speed_kmh = float(gun.get("muzzle_speed_kmh", 3000.0))
	# Opening cheat hint tells the AI the player's current position.
	_last_known_position = player.global_position
	_has_last_known = true
	_last_known_kind = "position"
	_last_visual_position = player.global_position
	_last_visual_direction = (player.global_position - enemy.global_position).normalized()
	_gun_heat_allowed = true
	_engaged_once = false
	_known_target_positions.clear()
	_target_model_memory.clear()
	_gunfight_target = null
	_gunfight_visual_ids.clear()
	_gunfight_missile_used.clear()
	_gun_target_id = 0
	_idle_side_fly_active = false
	_idle_reselect_timer = 0.0
	_side_plan_ids.clear()
	# Initial state is entered without a reaction delay.
	state = BigState.SEARCH
	_pending_state = -1


func _difficulty_delay() -> float:
	return _rng.randf_range(float(DELAY_MIN[_difficulty]), float(DELAY_MAX[_difficulty]))


func _difficulty_cycle() -> float:
	return _rng.randf_range(float(CYCLE_MIN[_difficulty]), float(CYCLE_MAX[_difficulty]))


func _cycle_for_other() -> float:
	return _rng.randf_range(float(CYCLE_MIN[_difficulty]), float(CYCLE_MAX[_difficulty]))


func _gun_preset_deg() -> float:
	return float(GUN_ERROR_DEG[_difficulty])


func get_difficulty_name() -> String:
	return DIFFICULTY_NAMES[_difficulty]


func tick(delta: float) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	if not bool(enemy.get("alive")):
		_request_cannon(false)
		return
	if _use_new_ai:
		_ensure_alive_focus()
		if player == null or not is_instance_valid(player) or not bool(player.get("alive")):
			_request_cannon(false)
			return
	elif player == null or not is_instance_valid(player) or not bool(player.get("alive")):
		_request_cannon(false)
		return
	if delta <= 0.0:
		return
	_time += delta
	_update_sensors(delta)
	var new_info := false
	var sig := _info_signature()
	if sig != _last_info_signature:
		new_info = true
		_last_info_signature = sig
	var safety := _safety_condition()
	if safety:
		_safety_was_active = true
		_request_cannon(false)
		_stop_chaff_round()
		_tick_safety_control(delta)
		return
	if _safety_was_active:
		_safety_was_active = false
		# Re-evaluate from scratch after protection; force a fresh information event.
		_pending_state = -1
		_pending_remaining = 0.0
		_defense_pending = false
		_defense_pending_remaining = 0.0
		new_info = true
	# Clear per-tick weapon request; state behavior may request again.
	_request_cannon(false)
	_update_state_machine(delta, new_info)
	match state:
		BigState.SEARCH:
			_tick_search(delta)
		BigState.MISSILE_ATTACK:
			_tick_attack(delta)
		BigState.MISSILE_DEFENSE:
			_tick_defense(delta)
		BigState.DOGFIGHT:
			_tick_dogfight(delta)


func _request_cannon(on: bool) -> void:
	if _enemy_cannon != null and is_instance_valid(_enemy_cannon) and _enemy_cannon.has_method("set_ai_fire_requested"):
		_enemy_cannon.call("set_ai_fire_requested", on)


func _safety_condition() -> bool:
	if bool(enemy.get("deep_stalled")) or bool(enemy.get("in_boundary_zone")):
		return true
	var band: float = GameUnits.km_to_world_pixels(GameUnits.BOUNDARY_BAND_KM)
	var speed_px_s: float = float(enemy.get("speed_kmh")) * GameUnits.PIXELS_PER_KM / 3600.0
	var forward := Vector2.UP.rotated(enemy.global_rotation)
	var future := enemy.global_position + forward * speed_px_s * BOUNDARY_LOOKAHEAD_SECONDS
	return future.x < band or future.x > GameUnits.MAP_SIZE.x - band or future.y < band or future.y > GameUnits.MAP_SIZE.y - band


func _info_signature() -> String:
	var ids: Array = _red_warnings.keys()
	ids.sort()
	var harmless: Array = _harmless_warning_ids.keys()
	harmless.sort()
	return "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		_own_lock, _ghost_active, _visual_active, _white_warning,
		str(ids), _player_aircraft_known, _gunfight_started,
		bool(enemy.get("deep_stalled")), bool(enemy.get("in_boundary_zone")), str(harmless)
	]


# ---------------------------------------------------------------------------
# Sensors, target memory, warnings and cheat hints
# ---------------------------------------------------------------------------

func _ensure_alive_focus() -> void:
	if player != null and is_instance_valid(player) and bool(player.get("alive")):
		return
	if _world == null:
		return
	var best: Node2D = null
	var best_distance := INF
	for child in _world.get_children():
		var candidate := child as Node2D
		if candidate == null or candidate == enemy or not is_instance_valid(candidate):
			continue
		if _team_id != "" and str(candidate.get("team_id")) == _team_id:
			continue
		if not candidate.has_method("take_hit") or not candidate.has_method("get_velocity_vector_kmh"):
			continue
		if not bool(candidate.get("alive")):
			continue
		var d := enemy.global_position.distance_to(candidate.global_position)
		if d < best_distance:
			best_distance = d
			best = candidate
	if best == null:
		return
	player = best
	var best_id := int(player.get_instance_id())
	_own_lock = false
	_own_lock_estimate.clear()
	_ghost_active = false
	_ghost_age = 0.0
	_visual_active = false
	_gunfight_started = false
	_gun_engage_initialized = false
	_gun_bite = false
	_engaged_once = false
	_gun_target_id = 0
	_own_approach = false
	_own_last_distance_km = -1.0
	_hint_timer = 0.0
	_known_target_positions[best_id] = player.global_position
	_last_lock_position = player.global_position
	_last_known_position = player.global_position
	_has_last_known = true
	_last_known_kind = "position"
	_last_visual_position = player.global_position
	_player_aircraft_known = _target_model_memory.has(best_id)
	if _player_aircraft_known:
		_identify_player()


func _update_gunfight_targets() -> void:
	if _world == null:
		return
	var own_vel: Vector2 = enemy.call("get_velocity_vector_kmh") if enemy.has_method("get_velocity_vector_kmh") else Vector2.ZERO
	var forward := Vector2.UP.rotated(enemy.global_rotation)
	var best: Node2D = null
	var best_angle := INF
	var now_ids: Dictionary = {}
	for child in _world.get_children():
		var candidate := child as Node2D
		if candidate == null or candidate == enemy or not is_instance_valid(candidate):
			continue
		if _team_id != "" and str(candidate.get("team_id")) == _team_id:
			continue
		if not candidate.has_method("take_hit") or not candidate.has_method("get_velocity_vector_kmh"):
			continue
		if not bool(candidate.get("alive")):
			continue
		var distance_km := enemy.global_position.distance_to(candidate.global_position) / GameUnits.PIXELS_PER_KM
		if distance_km > GUNFIGHT_RANGE_KM + 0.0001:
			continue
		var candidate_id := int(candidate.get_instance_id())
		now_ids[candidate_id] = true
		if not _gunfight_visual_ids.has(candidate_id):
			# Re-entering visual range grants a fresh one-missile gunfight quota.
			_gunfight_missile_used.erase(candidate_id)
		var candidate_vel: Vector2 = candidate.call("get_velocity_vector_kmh")
		var lead := AIMath.intercept(enemy.global_position, own_vel, candidate.global_position, candidate_vel, _gun_muzzle_speed_kmh, 20.0)
		var direction: Vector2 = lead["direction"] if bool(lead["valid"]) else candidate.global_position - enemy.global_position
		if direction.length_squared() <= 0.000001:
			continue
		var angle := absf(wrapf(direction.angle() - forward.angle(), -PI, PI))
		if angle < best_angle - 0.0001:
			best_angle = angle
			best = candidate
	_gunfight_visual_ids = now_ids
	_gunfight_target = best
	if best != null:
		var best_id := int(best.get_instance_id())
		if best_id != _gun_target_id:
			# Switching gun target starts its aiming error fresh.
			_gun_target_id = best_id
			_gun_engage_initialized = false
			_gun_error_shrink = 1.0
			_gun_bite_continuous = false
		player = best
	else:
		_gun_target_id = 0


func _nearest_known_contact() -> Dictionary:
	var best_id := 0
	var best_position := Vector2.ZERO
	var best_distance := INF
	for raw_id in _known_target_positions.keys():
		var position_value: Variant = _known_target_positions[raw_id]
		if typeof(position_value) != TYPE_VECTOR2:
			continue
		var d_km := enemy.global_position.distance_to(position_value as Vector2) / GameUnits.PIXELS_PER_KM
		if d_km < best_distance:
			best_distance = d_km
			best_position = position_value as Vector2
			best_id = int(raw_id)
	if best_id == 0:
		return {}
	return {
		"id": best_id,
		"position": best_position,
		"distance_km": best_distance,
		"aircraft_id": str(_target_model_memory.get(best_id, "")),
	}


func _build_new_warning_info(missile: Node2D) -> Dictionary:
	var info := {
		"missile": missile,
		"onset": _time,
		"escape_preferred": false,
		"escape_distance_km": 0.0,
		"safe_escape_seconds": 0.0,
	}
	var source := _nearest_known_contact()
	if source.is_empty():
		return info
	var model := str(source.get("aircraft_id", ""))
	if model.is_empty():
		# Unknown source/model: stay conservative (three-nine).
		return info
	var source_missile_id := GameConfig.get_missile_id_for_aircraft(model)
	var ref := AIMath.get_escape_reference(model, source_missile_id, _aircraft_id, float(DELAY_MAX[_difficulty]))
	var escape_distance := float(ref.get("D_escape_km", 0.0))
	info["escape_distance_km"] = escape_distance
	info["safe_escape_seconds"] = float(ref.get("T_safe_seconds", 0.0))
	if escape_distance > 0.0:
		info["escape_preferred"] = float(source.get("distance_km", 0.0)) > AIMath.ESCAPE_SELECTION_RATIO * escape_distance
	return info


func _update_sensors(delta: float) -> void:
	if _use_new_ai:
		_update_gunfight_targets()
	var enemy_alive := bool(enemy.get("alive"))
	var player_alive := bool(player.get("alive"))
	if not enemy_alive or not player_alive:
		_visual_active = false
		_own_lock = false
		_white_warning = false
		_ghost_active = false
		return
	var to_player := player.global_position - enemy.global_position
	var distance_km := to_player.length() / GameUnits.PIXELS_PER_KM
	_visual_active = distance_km <= GUNFIGHT_RANGE_KM
	if _visual_active:
		_visual_player_pos = player.global_position
		_visual_player_vel = player.call("get_velocity_vector_kmh") if player.has_method("get_velocity_vector_kmh") else Vector2.ZERO
		_last_visual_position = player.global_position
		if not to_player.is_zero_approx():
			_last_visual_direction = to_player.normalized()
	var was_visual := _was_visual_last_tick
	_was_visual_last_tick = _visual_active
	if _use_new_ai:
		# New mechanics: radar levels 1/2/4 and AI-owned radar.
		_refresh_new_radar_sensor(delta)
		# White RWR warning: any other aircraft's radar currently has this AI
		# locked as its fourth target. All-aspect.
		_white_warning = _incoming_radar_lock_exists()
	else:
		# Legacy Classic 1v1: the original single-target FlightController lock
		# + GHOST memory + player radar_locked white warning.
		_was_own_lock = _own_lock
		_own_lock = bool(enemy.get("radar_locked"))
		_own_lock_estimate = {}
		if _own_lock and enemy.has_method("get_lock_estimate"):
			_own_lock_estimate = enemy.call("get_lock_estimate")
		if _own_lock:
			var locked_pos: Vector2 = _own_lock_estimate.get("position", player.global_position)
			_last_lock_position = locked_pos
			_ghost_active = false
			_ghost_age = 0.0
		elif _was_own_lock:
			_ghost_active = true
			_ghost_age = 0.0
			_ghost_position = _last_lock_position
		if not _own_lock and _ghost_active:
			_ghost_age += delta
			if _ghost_age >= GameConfig.RADAR_GHOST_FADE_SECONDS:
				_ghost_active = false
		if _own_lock and not _player_aircraft_known:
			_identify_player()
		_white_warning = bool(player.get("radar_locked"))
	if _white_warning:
		_last_warning_dir = to_player.normalized()
	# Red incoming active-radar missile warnings (all hostile launchers).
	var active_ids: Dictionary = {}
	for m in _collect_incoming_missiles():
		if not is_instance_valid(m) or not bool(m.get("alive")):
			continue
		if not m.has_method("is_active_radar_threat") or not bool(m.call("is_active_radar_threat")):
			continue
		var id := int(m.get_instance_id())
		active_ids[id] = m
		if not _red_warnings.has(id):
			if _use_new_ai:
				_red_warnings[id] = _build_new_warning_info(m)
			else:
				var esc := false
				if _player_aircraft_known and _escape_distance_km > 0.0:
					var known := _tracking_target_info()
					if bool(known["known"]):
						var d_km := enemy.global_position.distance_to(known["position"]) / GameUnits.PIXELS_PER_KM
						esc = d_km > AIMath.ESCAPE_SELECTION_RATIO * _escape_distance_km
				_red_warnings[id] = {"missile": m, "onset": _time, "escape_preferred": esc}
	# Remove ended warnings and harmless markers for them.
	for id in _red_warnings.keys():
		if not active_ids.has(id):
			_red_warnings.erase(id)
			_harmless_warning_ids.erase(id)
	# Memory updates.
	if _visual_active or _own_lock:
		_last_known_position = _visual_player_pos if _visual_active else Vector2(_own_lock_estimate.get("position", player.global_position))
		_has_last_known = true
		_last_known_kind = "position"
		_hint_timer = 0.0
	elif _white_warning:
		_last_known_kind = "warning"
		_hint_timer = 0.0
	elif _has_last_known:
		if _last_known_kind == "position":
			var search_range_px := 4000.0
			if _enemy_radar != null:
				search_range_px = GameUnits.km_to_world_pixels(float(_enemy_radar.get("search_range_km")))
			if enemy.global_position.distance_to(_last_known_position) <= search_range_px + 0.001:
				_hint_timer += delta
				if _hint_timer >= 20.0:
					_apply_cheat_hint()
			else:
				_hint_timer = 0.0
		elif _last_known_kind == "warning":
			_hint_timer += delta
			if _hint_timer >= 30.0:
				_apply_cheat_hint()
	# Missile effectiveness + own approach binary trend.
	_update_missile_trends(delta)


func _collect_incoming_missiles() -> Array:
	var result: Array = []
	var managers: Array = []
	if not _incoming_missile_managers.is_empty():
		managers = _incoming_missile_managers
	elif _player_missiles != null:
		managers = [_player_missiles]
	for manager in managers:
		if manager == null or not is_instance_valid(manager) or not manager.has_method("get_alive_missiles"):
			continue
		for missile in manager.call("get_alive_missiles"):
			result.append(missile)
	return result


func _identify_player() -> void:
	_player_aircraft_known = true
	_player_aircraft_id = str(player.get("aircraft_id"))
	if _player_aircraft_id.is_empty():
		_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	_player_missile_id = GameConfig.get_missile_id_for_aircraft(_player_aircraft_id)
	var max_delay := float(DELAY_MAX[_difficulty])
	var ref := AIMath.get_escape_reference(_player_aircraft_id, _player_missile_id, _aircraft_id, max_delay)
	_escape_distance_km = float(ref.get("D_escape_km", 8.0))
	_safe_escape_seconds = float(ref.get("T_safe_seconds", 25.0))


func _refresh_new_radar_sensor(_delta: float) -> void:
	_was_own_lock = _own_lock
	if _new_radar == null or not is_instance_valid(_new_radar):
		return
	var snapshots: Array = _new_radar.call("get_snapshots")
	var active_by_target: Dictionary = {}
	var ghost_by_target: Dictionary = {}
	_known_target_positions.clear()
	for raw_snapshot in snapshots:
		var snapshot: Dictionary = raw_snapshot
		var target := snapshot.get("target") as Node2D
		if target == null or not is_instance_valid(target) or not bool(target.get("alive")):
			continue
		var target_id := int(target.get_instance_id())
		_known_target_positions[target_id] = snapshot.get("position", target.global_position)
		if int(snapshot.get("level", 0)) >= 2:
			_target_model_memory[target_id] = str(target.get("aircraft_id"))
		if bool(snapshot.get("ghost", false)):
			ghost_by_target[target_id] = snapshot
		else:
			active_by_target[target_id] = snapshot
	# Focus: nearest tracked (level >= 2) active target; if none, nearest
	# observed (level >= 1) active target. Level 1 already counts as "found".
	var best_target: Node2D = null
	var best_level := 0
	var best_distance := INF
	for raw_id in active_by_target.keys():
		var candidate_snapshot: Dictionary = active_by_target[raw_id]
		var candidate := candidate_snapshot.get("target") as Node2D
		if candidate == null or not is_instance_valid(candidate):
			continue
		var candidate_level := int(candidate_snapshot.get("level", 0))
		if candidate_level < 1:
			continue
		var candidate_distance := enemy.global_position.distance_to(candidate_snapshot.get("position", enemy.global_position))
		var better := best_target == null
		if not better:
			var candidate_tracked := candidate_level >= 2
			var best_tracked := best_level >= 2
			if candidate_tracked != best_tracked:
				better = candidate_tracked
			else:
				better = candidate_distance < best_distance - 0.001
		if better:
			best_target = candidate
			best_level = candidate_level
			best_distance = candidate_distance
	# Agreed 4 km lock hysteresis: keep the current tracked target unless a new
	# target is closer by MORE than 4 km. Invalid/dead current falls through.
	var force_idle_reselect := false
	if _use_new_ai:
		if _idle_side_fly_active:
			_idle_reselect_timer -= _delta
			if _idle_reselect_timer <= 0.0:
				_idle_reselect_timer = 2.0
				force_idle_reselect = true
		else:
			_idle_reselect_timer = 0.0
	if _use_new_ai and best_target != null and player != null and is_instance_valid(player) and bool(player.get("alive")):
		var current_snapshot: Dictionary = active_by_target.get(int(player.get_instance_id()), {})
		if not current_snapshot.is_empty() and int(current_snapshot.get("level", 0)) >= 2 and best_target != player:
			var current_distance := enemy.global_position.distance_to(current_snapshot.get("position", enemy.global_position))
			var new_distance := enemy.global_position.distance_to(best_target.global_position)
			var current_eligible := _ai_target_launch_eligible(player, current_snapshot.get("position", enemy.global_position))
			var new_eligible := _ai_target_launch_eligible(best_target, best_target.global_position)
			var should_switch := force_idle_reselect or current_distance - new_distance > 4.0 * GameUnits.PIXELS_PER_KM or (not current_eligible and new_eligible)
			if not should_switch:
				best_target = player
				best_level = int(current_snapshot.get("level", 2))
				best_distance = current_distance
	if _use_new_ai and _gunfight_target != null and is_instance_valid(_gunfight_target) and bool(_gunfight_target.get("alive")):
		if enemy.global_position.distance_to(_gunfight_target.global_position) / GameUnits.PIXELS_PER_KM <= GUNFIGHT_RANGE_KM + 0.0001:
			best_target = _gunfight_target
	if best_target != null and best_target != player:
		player = best_target
		var switched_id := int(player.get_instance_id())
		_own_lock = false
		_own_lock_estimate.clear()
		_ghost_active = false
		_ghost_age = 0.0
		_visual_active = false
		_gunfight_started = false
		_gun_engage_initialized = false
		_gun_bite = false
		_own_approach = false
		_own_last_distance_km = -1.0
		_hint_timer = 0.0
		_player_aircraft_known = _target_model_memory.has(switched_id)
		_last_lock_position = Vector2(_known_target_positions.get(switched_id, player.global_position))
		_last_known_position = _last_lock_position
		_has_last_known = true
		_last_known_kind = "position"
		_last_visual_position = _last_known_position
		if _player_aircraft_known:
			_identify_player()
	var current_id := int(player.get_instance_id())
	var active: Dictionary = active_by_target.get(current_id, {})
	var ghost: Dictionary = ghost_by_target.get(current_id, {})
	var active_level := int(active.get("level", 0))
	if active_level >= 2:
		if _new_radar.call("get_fourth_target") != player:
			_new_radar.call("ai_lock_target", player)
		_own_lock = _new_radar.call("get_fourth_target") == player
	else:
		_own_lock = false
		if _new_radar.call("get_fourth_target") != null:
			_new_radar.call("ai_unlock_target")
	if _own_lock:
		_engaged_once = true
	_own_lock_estimate = {}
	if _own_lock:
		var estimate: Dictionary = _new_radar.call("get_datalink_estimate_for", player)
		if estimate.is_empty():
			var velocity := Vector2.ZERO
			if player.has_method("get_velocity_vector_kmh"):
				velocity = player.call("get_velocity_vector_kmh")
			estimate = {
				"position": active.get("position", _last_lock_position),
				"velocity_kmh": velocity,
			}
		_own_lock_estimate = estimate
		_last_lock_position = estimate.get("position", _last_lock_position)
		_ghost_active = false
		_ghost_age = 0.0
	elif not active.is_empty():
		_last_lock_position = active.get("position", _last_lock_position)
		_last_known_position = active.get("position", _last_known_position)
		_has_last_known = true
		_last_known_kind = "position"
		_ghost_active = false
		_ghost_age = 0.0
	elif not ghost.is_empty():
		_ghost_active = true
		_ghost_position = ghost.get("position", _last_lock_position)
		_ghost_age = float(ghost.get("ghost_age", 0.0))
	else:
		_ghost_active = false
		_ghost_age = 0.0
	if _own_lock and not _player_aircraft_known:
		_identify_player()


func _incoming_radar_lock_exists() -> bool:
	if _world == null:
		return false
	for child in _world.get_children():
		if child == _new_radar or not child.has_method("get_fourth_target"):
			continue
		var radar_owner := child.get("_player") as Node2D
		if radar_owner != null and radar_owner != enemy and _team_id != "" and str(radar_owner.get("team_id")) == _team_id:
			continue
		if child.call("get_fourth_target") == enemy:
			return true
	return false


func _apply_cheat_hint() -> void:
	_last_known_position = player.global_position
	_has_last_known = true
	_last_known_kind = "position"
	_last_visual_position = player.global_position
	_hint_timer = 0.0


func _tracking_target_info() -> Dictionary:
	# Tracking-grade position (usable for gun/lead and effectiveness trend):
	# own radar lock, own GHOST, or 3 km visual. Not stale search memory.
	if _visual_active:
		return {"known": true, "position": _visual_player_pos, "velocity_kmh": _visual_player_vel, "source": "visual"}
	if _own_lock:
		var pos: Vector2 = _own_lock_estimate.get("position", player.global_position)
		var vel: Vector2 = _own_lock_estimate.get("velocity_kmh", Vector2.ZERO)
		return {"known": true, "position": pos, "velocity_kmh": vel, "source": "radar"}
	if _ghost_active:
		return {"known": true, "position": _ghost_position, "velocity_kmh": Vector2.ZERO, "source": "ghost"}
	return {"known": false, "position": Vector2.ZERO, "velocity_kmh": Vector2.ZERO, "source": "none"}


func _update_missile_trends(delta: float) -> void:
	var alive_missiles: Array = []
	if _enemy_missiles != null and _enemy_missiles.has_method("get_alive_missiles"):
		alive_missiles = _enemy_missiles.call("get_alive_missiles")
	var ids: Dictionary = {}
	for m in alive_missiles:
		if is_instance_valid(m):
			var id := int(m.get_instance_id())
			ids[id] = m
			var bound_target = m.get("_target") as Node2D
			var target_id := int(bound_target.get_instance_id()) if bound_target != null and is_instance_valid(bound_target) else 0
			if not _missile_states.has(id):
				_missile_states[id] = {"effective": true, "last_distance": null, "target_id": target_id}
			else:
				_missile_states[id]["target_id"] = target_id
	for id in _missile_states.keys():
		if not ids.has(id):
			_missile_states.erase(id)
	_eval_timer += delta
	if _eval_timer >= APPROACH_WINDOW - 0.000001:
		_eval_timer = fmod(_eval_timer, APPROACH_WINDOW)
		var info := _tracking_target_info()
		var primary_known := bool(info["known"])
		# Evaluate each missile only against the target it is actually bound to
		# (not the current primary target). Any bound target still closing counts
		# as effective regardless of datalink/guidance mode.
		for m in alive_missiles:
			if not is_instance_valid(m):
				continue
			var m_node: Node2D = m
			var id := int(m_node.get_instance_id())
			if not _missile_states.has(id):
				continue
			var state_info: Dictionary = _missile_states[id]
			var target_id := int(state_info.get("target_id", 0))
			var target_pos: Vector2
			var target_known := false
			if target_id != 0:
				if target_id == int(player.get_instance_id()) and primary_known:
					target_pos = info["position"]
					target_known = true
				elif _known_target_positions.has(target_id):
					target_pos = _known_target_positions[target_id]
					target_known = true
			if target_known:
				var d_km: float = m_node.global_position.distance_to(target_pos) / GameUnits.PIXELS_PER_KM
				if state_info["last_distance"] != null:
					var delta_d: float = d_km - float(state_info["last_distance"])
					if delta_d < -APPROACH_DEADZONE_KM:
						state_info["effective"] = true
					elif delta_d > APPROACH_DEADZONE_KM:
						state_info["effective"] = false
				state_info["last_distance"] = d_km
				_missile_states[id] = state_info
		if primary_known:
			var target_pos: Vector2 = info["position"]
			var own_d_km := enemy.global_position.distance_to(target_pos) / GameUnits.PIXELS_PER_KM
			if _own_last_distance_km >= 0.0:
				var own_delta := own_d_km - _own_last_distance_km
				if own_delta < -APPROACH_DEADZONE_KM:
					_own_approach = true
				elif own_delta > APPROACH_DEADZONE_KM:
					_own_approach = false
			_own_last_distance_km = own_d_km
		else:
			# Target position unknown: keep prior effectiveness judgments and do
			# not pretend to know whether any missile is closing.
			_own_last_distance_km = -1.0
			_own_approach = false


func _effective_missile_count_for(target: Node2D) -> int:
	if target == null or not is_instance_valid(target):
		return 0
	var target_id := int(target.get_instance_id())
	var count := 0
	for id in _missile_states.keys():
		var state_info: Dictionary = _missile_states[id]
		if int(state_info.get("target_id", 0)) == target_id and bool(state_info.get("effective", false)):
			count += 1
	return count


func _effective_missile_count() -> int:
	var n := 0
	for id in _missile_states.keys():
		if bool(_missile_states[id].get("effective", false)):
			n += 1
	return n


func _defense_warning_ids() -> Array:
	var ids: Array = []
	for id in _red_warnings.keys():
		if not _harmless_warning_ids.has(id):
			ids.append(id)
	ids.sort_custom(func(a, b): return float(_red_warnings[a]["onset"]) < float(_red_warnings[b]["onset"]))
	return ids


func _highest_priority_warning_id() -> int:
	var ids := _defense_warning_ids()
	if ids.is_empty():
		return 0
	return int(ids[0])


func _warning_missile(id: int) -> Node2D:
	if _red_warnings.has(id):
		var m = _red_warnings[id].get("missile")
		if m != null and is_instance_valid(m):
			return m
	return null


# ---------------------------------------------------------------------------
# Big-state transitions with D as debounce; defense gets one guaranteed D
# ---------------------------------------------------------------------------

func _update_state_machine(delta: float, new_info: bool) -> void:
	var red_ids := _defense_warning_ids()
	var defense_needed := not red_ids.is_empty()
	# A newly seen 3 km visual contact immediately starts the terminal gunfight
	# unless a higher-priority defense is currently active/pending.
	if _visual_active and not _gunfight_started:
		_gunfight_started = true
		if state != BigState.MISSILE_DEFENSE and not _defense_pending:
			_enter_state(BigState.DOGFIGHT)
			return
	# Start a defense-locked D on any evaluation that sees an active warning.
	if defense_needed and state != BigState.MISSILE_DEFENSE and not _defense_pending:
		_defense_pending = true
		_defense_pending_remaining = _difficulty_delay()
		_pending_state = -1
		_pending_remaining = 0.0
	if _defense_pending:
		if not defense_needed:
			# The condition no longer holds at execution time: cancel.
			_defense_pending = false
			_defense_pending_remaining = 0.0
		else:
			_defense_pending_remaining -= delta
			if _defense_pending_remaining <= 0.0:
				_defense_pending = false
				_defense_pending_remaining = 0.0
				_enter_state(BigState.MISSILE_DEFENSE, true)
				return
	if _defense_pending:
		return
	if state == BigState.MISSILE_DEFENSE:
		if defense_needed:
			_pending_state = -1
			_pending_remaining = 0.0
			return
		var desired_exit := _desired_nondefense_state()
		_update_pending(desired_exit, new_info, delta)
		return
	if defense_needed:
		return
	var desired := _desired_nondefense_state()
	_update_pending(desired, new_info, delta)


func _desired_nondefense_state() -> int:
	if _gunfight_started:
		return BigState.DOGFIGHT
	if _use_new_ai:
		if _own_lock or _control_distance_active or _engaged_once:
			return BigState.MISSILE_ATTACK
	elif _own_lock:
		return BigState.MISSILE_ATTACK
	return BigState.SEARCH


func _update_pending(desired: int, new_info: bool, delta: float) -> void:
	if desired == state:
		_pending_state = -1
		_pending_remaining = 0.0
		return
	if _pending_state != desired:
		_pending_state = desired
		_pending_remaining = _difficulty_delay()
	elif new_info:
		# Every new information event re-evaluates and waits one full fresh D.
		_pending_remaining = _difficulty_delay()
	if _pending_state < 0:
		return
	_pending_remaining -= delta
	if _pending_remaining <= 0.0:
		var next_state := _pending_state
		_pending_state = -1
		_pending_remaining = 0.0
		_enter_state(next_state)


func _enter_state(next_state: int, is_defense: bool = false) -> void:
	var old_state := state
	state = next_state
	_pending_state = -1
	_pending_remaining = 0.0
	if next_state == BigState.DOGFIGHT and old_state != BigState.DOGFIGHT:
		_gun_engage_initialized = false
	if next_state == BigState.MISSILE_ATTACK:
		_side_on_active = false
		_control_distance_active = false
	elif next_state != BigState.MISSILE_ATTACK:
		_side_on_active = false
		_control_distance_active = false
	if next_state != BigState.MISSILE_DEFENSE:
		_leave_defense()
	if is_defense:
		_enter_defense()


func _enter_defense() -> void:
	_gun_engage_initialized = false
	_request_cannon(false)
	var id := _highest_priority_warning_id()
	_defense_mode = "three_nine"
	if id != 0:
		var winfo: Dictionary = _red_warnings[id]
		if bool(winfo.get("escape_preferred", false)):
			_defense_mode = "escape"
		if winfo.has("escape_distance_km") and float(winfo["escape_distance_km"]) > 0.0:
			_escape_distance_km = float(winfo["escape_distance_km"])
		if winfo.has("safe_escape_seconds") and float(winfo["safe_escape_seconds"]) > 0.0:
			_safe_escape_seconds = float(winfo["safe_escape_seconds"])
	_three_nine_has_heading = false
	_three_nine_error_shrink = 1.0
	_three_nine_priority_id = 0
	_three_nine_error_rad = 0.0
	_chaff_round_active = false
	_chaff_round_remaining = 0
	_chaff_release_timer = 0.0
	_chaff_interval_timer = 0.0


func _leave_defense() -> void:
	_chaff_round_active = false
	_chaff_round_remaining = 0
	_chaff_release_timer = 0.0
	_chaff_interval_timer = 0.0
	_three_nine_has_heading = false
	_three_nine_error_shrink = 1.0
	_three_nine_priority_id = 0


func _reset_chaff_round_on_warning_end() -> void:
	_chaff_round_active = false
	_chaff_round_remaining = 0
	_chaff_release_timer = 0.0
	_chaff_interval_timer = 0.0


func _stop_chaff_round() -> void:
	_chaff_round_active = false
	_chaff_round_remaining = 0
	_chaff_release_timer = 0.0


# ---------------------------------------------------------------------------
# Control helpers
# ---------------------------------------------------------------------------

func _current_forward_angle() -> float:
	return enemy.global_rotation - PI * 0.5


func _desired_rotation_for_forward_angle(forward_angle: float) -> float:
	return forward_angle + PI * 0.5


func _steer_to_forward_angle(desired_forward: float, delta: float) -> float:
	var error := wrapf(_desired_rotation_for_forward_angle(desired_forward) - enemy.global_rotation, -PI, PI)
	var steer_input := clampf(error * 3.0, -1.0, 1.0)
	var error_deg := absf(rad_to_deg(error))
	if not _turn_latched() and error_deg > 70.0:
		_set_turn_latched(true)
	elif _turn_latched() and error_deg < 60.0 and state != BigState.DOGFIGHT:
		_set_turn_latched(false)
	var corner := _turn_latched() or state == BigState.DOGFIGHT
	_apply_throttle_intent(corner, delta)
	enemy.call("set_ai_control", steer_input, _intent_throttle, _intent_afterburner)
	return error


var _turn_latched_state: bool = false
var _intent_throttle: float = 100.0
var _intent_afterburner: bool = true


func _turn_latched() -> bool:
	return _turn_latched_state


func _set_turn_latched(v: bool) -> void:
	_turn_latched_state = v


func _apply_throttle_intent(control_speed: bool, _delta: float) -> void:
	if not control_speed:
		_intent_throttle = 100.0
		_intent_afterburner = true
		return
	var target := float(enemy.get("lift_corner_speed_kmh"))
	var speed := float(enemy.get("speed_kmh"))
	if speed > target + 20.0:
		_intent_afterburner = false
		_intent_throttle = clampf(100.0 * target / maxf(speed, 1.0), 0.0, 100.0)
	elif speed < target - 20.0:
		_intent_afterburner = true
		_intent_throttle = 100.0
	else:
		_intent_afterburner = false
		_intent_throttle = 100.0


func _tick_safety_control(delta: float) -> void:
	if bool(enemy.get("deep_stalled")):
		# Straighten to reduce turn drag and use full acceleration to recover.
		enemy.call("set_ai_control", 0.0, 100.0, true)
		_turn_latched_state = false
		return
	var to_center := (GameUnits.MAP_CENTER - enemy.global_position).normalized()
	if to_center.length_squared() <= 0.0001:
		to_center = Vector2.UP
	_steer_to_forward_angle(to_center.angle(), delta)


# ---------------------------------------------------------------------------
# Behaviour: SEARCH / MISSILE_ATTACK / DOGFIGHT / DEFENSE
# ---------------------------------------------------------------------------

func _tick_search(delta: float) -> void:
	_request_cannon(false)
	var desired_forward := _current_forward_angle()
	var to_target := Vector2.ZERO
	var has_dir := false
	if _own_lock and not _own_lock_estimate.is_empty():
		to_target = Vector2(_own_lock_estimate.get("position", player.global_position)) - enemy.global_position
		has_dir = to_target.length_squared() > 0.0001
	elif _white_warning:
		to_target = player.global_position - enemy.global_position
		if to_target.length_squared() > 0.0001:
			_last_warning_dir = to_target.normalized()
			has_dir = true
		else:
			to_target = _last_warning_dir
			has_dir = true
	elif _has_last_known:
		to_target = _last_known_position - enemy.global_position
		has_dir = to_target.length_squared() > 0.0001
	if has_dir:
		desired_forward = to_target.angle()
	_steer_to_forward_angle(desired_forward, delta)


## Minimal circular arc covering the given absolute bearings. Brute force is
## tiny here (at most 4 side-fly targets). Ties choose the first candidate
## order deterministically.
func _ai_target_launch_eligible(target: Node2D, target_position: Vector2) -> bool:
	if target == null or not is_instance_valid(target) or not bool(target.get("alive")):
		return false
	if int(enemy.get("missile_count")) <= 1:
		return false
	var distance_km := enemy.global_position.distance_to(target_position) / GameUnits.PIXELS_PER_KM
	if distance_km > pref_b_km:
		return false
	var direction := target_position - enemy.global_position
	if direction.length_squared() <= 0.000001:
		return false
	var forward := Vector2.UP.rotated(enemy.global_rotation)
	if rad_to_deg(absf(forward.angle_to(direction))) > 30.0 + 0.0001:
		return false
	return _effective_missile_count_for(target) < (1 if _use_new_ai else 2)


func _minimal_cover_arc(bearings: Array) -> Dictionary:
	if bearings.is_empty():
		return {"width": 0.0, "center": 0.0}
	var best_width := TAU + 1.0
	var best_start := 0.0
	for start_index in range(bearings.size()):
		var start := float(bearings[start_index])
		var max_delta := 0.0
		for other in bearings:
			var delta := fposmod(float(other) - start, TAU)
			if delta > max_delta:
				max_delta = delta
		if max_delta < best_width - 0.000001:
			best_width = max_delta
			best_start = start
		elif absf(max_delta - best_width) <= 0.000001:
			# Opposite/equal-width tie: prefer the arc center requiring less turn
			# from the current nose; if still equal keep the first (earlier found).
			var candidate_center := wrapf(start + max_delta * 0.5, -PI, PI)
			var best_center := wrapf(best_start + best_width * 0.5, -PI, PI)
			if absf(wrapf(candidate_center - _current_forward_angle(), -PI, PI)) < absf(wrapf(best_center - _current_forward_angle(), -PI, PI)) - 0.000001:
				best_width = max_delta
				best_start = start
	return {"width": best_width, "center": wrapf(best_start + best_width * 0.5, -PI, PI)}


## Public/testable multi-target side-fly plan:
## 1. candidate = all active non-GHOST radar targets with level >= 2;
## 2. sort by distance to this AI, keep at most 4 nearest;
## 3. from nearest outwards, add one at a time and find the minimum covering
##    arc; stop at the first candidate that no longer fits (no skipping);
## 4. fit means the sector can be pushed to one cone side with 5 degree
##    margin: width/2 + 5 <= search half-angle;
## 5. lateral offset = min(half-angle - 5 - width/2, 90 degrees).
## Returns {} when no candidate fits.
func compute_side_fly_plan(snapshots: Array, half_angle_deg: float, allowed_ids: Array = []) -> Dictionary:
	var candidates: Array = []
	for raw_snapshot in snapshots:
		var snapshot: Dictionary = raw_snapshot
		if bool(snapshot.get("ghost", false)):
			continue
		if int(snapshot.get("level", 0)) < 2:
			continue
		if not allowed_ids.is_empty():
			var raw_target = snapshot.get("target")
			if raw_target == null or not is_instance_valid(raw_target) or not allowed_ids.has(int(raw_target.get_instance_id())):
				continue
		var position: Vector2 = snapshot.get("position", enemy.global_position)
		candidates.append({
			"position": position,
			"distance": enemy.global_position.distance_to(position),
			"target": snapshot.get("target"),
		})
	candidates.sort_custom(func(a, b): return float(a["distance"]) < float(b["distance"]))
	if candidates.size() > SIDE_FLY_TARGET_LIMIT:
		candidates.resize(SIDE_FLY_TARGET_LIMIT)
	var plan: Dictionary = {}
	var bearings: Array = []
	for candidate in candidates:
		var target_position: Vector2 = candidate["position"]
		bearings.append((target_position - enemy.global_position).angle())
		var arc := _minimal_cover_arc(bearings)
		var width_deg := rad_to_deg(float(arc["width"]))
		if width_deg * 0.5 > half_angle_deg - 5.0 + 0.0001:
			break
		var offset_deg := minf(maxf(half_angle_deg - 5.0 - width_deg * 0.5, 0.0), 90.0)
		plan = {
			"valid": true,
			"count": bearings.size(),
			"width_deg": width_deg,
			"offset_deg": offset_deg,
			"center_bearing": float(arc["center"]),
			"targets": candidates.slice(0, bearings.size()),
		}
	return plan


func _tick_attack(delta: float) -> void:
	_idle_side_fly_active = false
	var info := _tracking_target_info()
	var desired_forward := _current_forward_angle()
	var has_target := bool(info["known"])
	var remaining := int(enemy.get("missile_count"))
	if _control_distance_active and remaining <= 1:
		_control_distance_active = false
	if _control_distance_active:
		# Distance recovery must finish even if the target leaves the radar cone
		# and the radar unlocks during the turn-away. Use the best available
		# reference (live/estimate/ghost/last known) and keep flying away.
		var reference_pos: Vector2 = _last_known_position
		if has_target:
			reference_pos = Vector2(info["position"])
		var away := enemy.global_position - reference_pos
		var control_distance_km := away.length() / GameUnits.PIXELS_PER_KM
		if control_distance_km >= pref_high_km - 0.02:
			_control_distance_active = false
		else:
			var away_forward := away.angle() if away.length_squared() > 0.0001 else _current_forward_angle()
			_steer_to_forward_angle(away_forward, delta)
			return
	if not has_target:
		# During a lock-loss exit delay or GHOST, head toward the best search
		# direction: warning bearing, ghost position, or last known position.
		if _white_warning:
			desired_forward = _last_warning_dir.angle()
		elif _has_last_known:
			var p := _last_known_position - enemy.global_position
			if p.length_squared() > 0.0001:
				desired_forward = p.angle()
		_steer_to_forward_angle(desired_forward, delta)
		return
	var target_pos: Vector2 = info["position"]
	var to_target := target_pos - enemy.global_position
	var distance_km := to_target.length() / GameUnits.PIXELS_PER_KM
	var target_angle := to_target.angle() if to_target.length_squared() > 0.0001 else _current_forward_angle()
	var effective := _effective_missile_count_for(player)
	## New AI: one effective missile per bound target. Legacy
	## Classic keeps its original two-effective-missile standoff/control rule.
	var effective_goal := 1 if _use_new_ai else 2
	var side_on := false
	# 1) Last missile is reserved in ordinary missile combat: close to 3 km.
	if remaining <= 1:
		_control_distance_active = false
		_side_on_active = false
		desired_forward = target_angle
	elif effective >= effective_goal and distance_km < pref_low_km:
		_control_distance_active = true
		_side_on_active = false
		desired_forward = (enemy.global_position - target_pos).angle()
	elif effective < effective_goal:
		# Need/re-fire a missile: nose toward target to get the ±30° solution.
		_side_on_active = false
		desired_forward = target_angle
	else:
		# Multi-target standoff: keep as many nearest tracked targets as fit,
		# at most SIDE_FLY_TARGET_LIMIT (4), in one covering sector pushed to
		# one side of the radar cone. Never skip an unfitting nearer target.
		var half_angle := 60.0
		if _enemy_radar != null:
			half_angle = float(_enemy_radar.get("search_half_angle_deg"))
		var side_plan: Dictionary = {}
		if _new_radar != null and is_instance_valid(_new_radar):
			var live_snapshots: Array = _new_radar.call("get_snapshots")
			if _use_new_ai and _side_on_active and not _side_plan_ids.is_empty():
				var has_new_tracked := false
				for raw_snap in live_snapshots:
					var snap: Dictionary = raw_snap
					if bool(snap.get("ghost", false)) or int(snap.get("level", 0)) < 2:
						continue
					var snap_target = snap.get("target")
					if snap_target != null and is_instance_valid(snap_target) and not _side_plan_ids.has(int(snap_target.get_instance_id())):
						has_new_tracked = true
						break
				if not has_new_tracked:
					side_plan = compute_side_fly_plan(live_snapshots, half_angle, _side_plan_ids)
				if not bool(side_plan.get("valid", false)):
					_side_plan_ids.clear()
			if side_plan.is_empty():
				side_plan = compute_side_fly_plan(live_snapshots, half_angle)
		if not _use_new_ai:
			_side_plan_ids.clear()
		elif bool(side_plan.get("valid", false)):
			_side_plan_ids.clear()
			for item in side_plan.get("targets", []):
				var held = item.get("target")
				if held != null and is_instance_valid(held):
					_side_plan_ids.append(int(held.get_instance_id()))
		if bool(side_plan.get("valid", false)):
			if not _side_on_active:
				var rel_plan := wrapf(float(side_plan["center_bearing"]) - _current_forward_angle(), -PI, PI)
				_side_sign = 1.0 if rel_plan >= 0.0 else -1.0
				_side_on_active = true
			_side_on_active = true
			_idle_side_fly_active = true
			side_on = true
			desired_forward = float(side_plan["center_bearing"]) - _side_sign * deg_to_rad(float(side_plan["offset_deg"]))
		else:
			# Legacy single-target fallback when no multi-target plan is valid.
			if not _side_on_active:
				var rel := wrapf(target_angle - _current_forward_angle(), -PI, PI)
				_side_sign = 1.0 if rel >= 0.0 else -1.0
				_side_on_active = true
			side_on = true
			var aspect := deg_to_rad(minf(maxf(half_angle - 5.0, 1.0), 90.0))
			desired_forward = target_angle - _side_sign * aspect
	# Ordinary missile launch gate (not in gunfight).
	if (
		not _control_distance_active
		and remaining > 1
		and _own_lock
		and _has_last_known
		and _own_approach
		and effective < effective_goal
		and distance_km <= pref_b_km
	):
		var forward := Vector2.UP.rotated(enemy.global_rotation)
		var dir := to_target.normalized() if to_target.length_squared() > 0.0001 else forward
		var angle_deg := rad_to_deg(absf(forward.angle_to(dir)))
		if angle_deg <= 30.0 + 0.0001:
			if _enemy_missiles != null and _enemy_missiles.has_method("try_fire_ai"):
				_enemy_missiles.call("try_fire_ai", player)
	_steer_to_forward_angle(desired_forward, delta)


func _tick_dogfight(delta: float) -> void:
	# Terminal state: never leaves. Within 3 km visual contact = continuous
	# gunfight; beyond 3 km = full-speed re-close/search, no standoff/control.
	if _visual_active:
		_visual_lost_timer = 0.0
		_tick_visual_gunfight(delta)
		return
	# Left visual range: the terminal gunfight continues as re-close/search.
	_gun_engage_initialized = false
	_gun_bite = false
	_request_cannon(false)
	_visual_lost_timer += delta
	var guidance_pos := _last_visual_position
	if _own_lock and not _own_lock_estimate.is_empty():
		guidance_pos = Vector2(_own_lock_estimate.get("position", player.global_position))
		_visual_lost_timer = 0.0
		_last_visual_position = guidance_pos
	elif _has_last_known:
		guidance_pos = _last_known_position
	if _visual_lost_timer >= VISUAL_LOSS_SEARCH_SECONDS:
		if _use_new_ai and int(enemy.get("missile_count")) > 1:
			# Not missile-tight: after the 30 s visual search, leave the
			# gunfight and re-evaluate the nearest target in missile combat.
			_gunfight_started = false
			_gunfight_missile_used.clear()
			_gunfight_visual_ids.clear()
			_visual_lost_timer = 0.0
			_pending_state = -1
			_pending_remaining = 0.0
			_enter_state(BigState.SEARCH)
			return
		_apply_cheat_hint()
		guidance_pos = _last_known_position
		_visual_lost_timer = 0.0
	var desired_forward := _current_forward_angle()
	var to_pos := guidance_pos - enemy.global_position
	if to_pos.length_squared() > 0.0001:
		desired_forward = to_pos.angle()
	_steer_to_forward_angle(desired_forward, delta)


func _tick_visual_gunfight(delta: float) -> void:
	var target_pos: Vector2 = _visual_player_pos
	var target_vel: Vector2 = _visual_player_vel
	var to_target := target_pos - enemy.global_position
	var distance_km := to_target.length() / GameUnits.PIXELS_PER_KM
	var forward := Vector2.UP.rotated(enemy.global_rotation)
	var current_forward_angle := _current_forward_angle()
	var own_vel: Vector2 = enemy.call("get_velocity_vector_kmh") if enemy.has_method("get_velocity_vector_kmh") else Vector2.ZERO
	var lead := AIMath.intercept(enemy.global_position, own_vel, target_pos, target_vel, _gun_muzzle_speed_kmh, 20.0)
	var lead_valid := bool(lead["valid"])
	var lead_dir: Vector2 = lead["direction"]
	var lead_angle := lead_dir.angle()
	_gun_last_lead_valid = lead_valid
	# Bite uses the exact lead point relative to the current nose, ±20°.
	_gun_bite = lead_valid and rad_to_deg(absf(wrapf(lead_angle - current_forward_angle, -PI, PI))) <= GUN_BITE_DEG + 0.0001
	# First sampling on entering visual gunfight is immediate, using the preset.
	if not _gun_engage_initialized:
		_gun_engage_initialized = true
		_gun_error_shrink = 1.0
		_sample_gun_error(distance_km)
		_gun_correction_timer = _difficulty_cycle()
		_gun_bite_continuous = _gun_bite
	else:
		if not _gun_bite:
			# Any moment not biting immediately restores the preset range.
			_gun_error_shrink = 1.0
			_gun_bite_continuous = false
		_gun_correction_timer -= delta
		if _gun_correction_timer <= 0.0:
			if _gun_bite and _gun_bite_continuous:
				_gun_error_shrink *= 0.95
			else:
				_gun_error_shrink = 1.0
			_sample_gun_error(distance_km)
			_gun_correction_timer = _difficulty_cycle()
			_gun_bite_continuous = _gun_bite
	# Aiming: every frame aim at the exact lead direction + current sampled error.
	var desired_forward := lead_angle + _gun_error_rad
	if not lead_valid:
		desired_forward = to_target.angle() + _gun_error_rad
	_steer_to_forward_angle(desired_forward, delta)
	# Weapon priority (Plan A): fire remaining missiles first until exhausted;
	# only then use the cannon. In gunfight the missile gate is bite + real
	# radar lock + ammo + cooldown (no preference/approach/effective/reserve).
	var remaining := int(enemy.get("missile_count"))
	var gun_target_id := int(player.get_instance_id())
	var can_use_gunfight_missile := remaining > 0 and (not _use_new_ai or not _gunfight_missile_used.has(gun_target_id))
	if can_use_gunfight_missile:
		_request_cannon(false)
		if _gun_bite and _own_lock:
			if _enemy_missiles != null and _enemy_missiles.has_method("try_fire_ai"):
				if bool(_enemy_missiles.call("try_fire_ai", player)) and _use_new_ai:
					# One missile quota per enemy in this gunfight; re-entering
					# visual range grants a fresh quota for that enemy.
					_gunfight_missile_used[gun_target_id] = true
		# Keep the cannon heat latch updated even while not firing.
		_update_cannon_heat_latch()
		return
	# Cannon only after all missiles are exhausted.
	_update_cannon_heat_latch()
	var can_fire := (
		_gun_bite
		and distance_km <= GUN_FIRE_RANGE_KM + 0.0001
		and _gun_heat_allowed
		and _enemy_cannon != null
		and not bool(_enemy_cannon.call("is_reloading"))
		and int(_enemy_cannon.call("get_ammo")) > 0
	)
	_request_cannon(can_fire)


func _sample_gun_error(distance_km: float) -> void:
	var base_deg := _gun_preset_deg() * clampf(distance_km / 2.5, 0.0, 1.0)
	var bound := deg_to_rad(base_deg) * _gun_error_shrink
	_gun_error_rad = _rng.randf_range(-bound, bound)


func _update_cannon_heat_latch() -> void:
	if _enemy_cannon == null:
		_gun_heat_allowed = false
		return
	var heat := float(_enemy_cannon.call("get_heat_fraction"))
	var next_overheat := bool(_enemy_cannon.call("next_shot_would_overheat"))
	if _gun_heat_allowed:
		if heat >= GUN_HEAT_STOP or next_overheat:
			_gun_heat_allowed = false
	else:
		if heat <= GUN_HEAT_RESUME and not next_overheat:
			_gun_heat_allowed = true


# ---------------------------------------------------------------------------
# Missile defense
# ---------------------------------------------------------------------------

func _tick_defense(delta: float) -> void:
	_request_cannon(false)
	var ids := _defense_warning_ids()
	if ids.is_empty():
		# Warning(s) ended: stop chaff immediately. The state switch exits
		# through the normal pending D; during that wait hold heading/AB.
		_stop_chaff_round()
		_steer_to_forward_angle(_current_forward_angle(), delta)
		return
	var top_id := int(ids[0])
	if _defense_mode == "escape":
		_tick_reverse_escape(top_id, ids, delta)
	else:
		_tick_three_nine(top_id, delta)


func _tick_reverse_escape(top_id: int, ids: Array, delta: float) -> void:
	_stop_chaff_round()
	var missile := _warning_missile(top_id)
	if missile == null:
		_steer_to_forward_angle(_current_forward_angle(), delta)
		return
	var away := enemy.global_position - missile.global_position
	var desired_forward := away.angle() if away.length_squared() > 0.0001 else _current_forward_angle()
	# Conservative T_safe early-stop: only when every still-active warning has
	# reached its own safe deadline. Old warnings become harmless; a genuinely
	# new warning id is evaluated normally later.
	var all_safe := true
	for id in ids:
		if _red_warnings.has(id):
			var onset := float(_red_warnings[id]["onset"])
			var warning_safe := float(_red_warnings[id].get("safe_escape_seconds", _safe_escape_seconds))
			if warning_safe <= 0.0:
				warning_safe = _safe_escape_seconds
			if _time - onset < warning_safe:
				all_safe = false
				break
	if all_safe:
		for id in ids:
			_harmless_warning_ids[id] = true
		var next_state := _desired_nondefense_state()
		_enter_state(next_state)
		match next_state:
			BigState.SEARCH:
				_tick_search(delta)
			BigState.MISSILE_ATTACK:
				_tick_attack(delta)
			BigState.DOGFIGHT:
				_tick_dogfight(delta)
		return
	_steer_to_forward_angle(desired_forward, delta)


func _tick_three_nine(top_id: int, delta: float) -> void:
	var missile := _warning_missile(top_id)
	if missile == null:
		_stop_chaff_round()
		_steer_to_forward_angle(_current_forward_angle(), delta)
		return
	var to_missile := missile.global_position - enemy.global_position
	var warning_bearing := to_missile.angle() if to_missile.length_squared() > 0.0001 else 0.0
	if not _three_nine_has_heading or _three_nine_priority_id != top_id:
		# New defense/signal: first error sample uses the preset range and is
		# taken immediately. Subsequent corrections for this same signal shrink
		# by 1% before sampling.
		_three_nine_priority_id = top_id
		_three_nine_error_shrink = 1.0
		_three_nine_error_rad = _sample_three_nine_error()
		_choose_three_nine_heading(warning_bearing)
		_three_nine_correction_timer = _cycle_for_other()
		_three_nine_has_heading = true
		_chaff_interval_timer = 0.0
		_chaff_round_active = false
	else:
		_three_nine_correction_timer -= delta
		if _three_nine_correction_timer <= 0.0:
			_three_nine_error_shrink *= 0.99
			_three_nine_error_rad = _sample_three_nine_error()
			_choose_three_nine_heading(warning_bearing)
			_three_nine_correction_timer = _cycle_for_other()
	_steer_to_forward_angle(_three_nine_heading_rad, delta)
	_update_three_nine_chaff(delta)


func _sample_three_nine_error() -> float:
	var bound := deg_to_rad(_gun_preset_deg()) * _three_nine_error_shrink
	return _rng.randf_range(-bound, bound)


func _choose_three_nine_heading(warning_bearing: float) -> void:
	# Always choose the nearer of the two perpendicular (3/9 o'clock) sides,
	# then add this cycle's sampled error angle. Heading is held until the next
	# correction cycle.
	var current := _current_forward_angle()
	var cand_a := wrapf(warning_bearing + PI * 0.5 - current, -PI, PI)
	var cand_b := wrapf(warning_bearing - PI * 0.5 - current, -PI, PI)
	var side := 1.0 if absf(cand_a) <= absf(cand_b) else -1.0
	_three_nine_heading_rad = wrapf(warning_bearing + side * PI * 0.5 + _three_nine_error_rad, -PI, PI)


func _update_three_nine_chaff(delta: float) -> void:
	if _chaff == null:
		return
	var aligned := absf(rad_to_deg(wrapf(_three_nine_heading_rad - _current_forward_angle(), -PI, PI))) <= THREE_NINE_ALIGN_DEG + 0.0001
	if not _chaff_round_active:
		if _chaff_interval_timer > 0.0:
			_chaff_interval_timer = maxf(0.0, _chaff_interval_timer - delta)
			return
		if not aligned:
			return
		var max_count := int(_chaff.call("get_max_charges", _chaff_owner))
		var remaining := int(_chaff.call("get_remaining_charges", _chaff_owner))
		var planned := 0
		if max_count > 0:
			if float(remaining) >= 0.5 * float(max_count):
				planned = 3
			elif float(remaining) >= 0.2 * float(max_count):
				planned = 2
			elif remaining > 0:
				planned = 1
		if planned <= 0:
			return
		_chaff_round_active = true
		_chaff_round_remaining = planned
		_chaff_release_timer = 0.0
	if _chaff_round_active:
		_chaff_release_timer -= delta
		if _chaff_release_timer <= 0.0:
			var deployed := false
			if _chaff_deploy_method == "try_deploy_owner":
				deployed = bool(_chaff.call(_chaff_deploy_method, _chaff_owner))
			else:
				deployed = bool(_chaff.call(_chaff_deploy_method))
			if deployed:
				_chaff_round_remaining -= 1
				_chaff_release_timer = 0.5
				if _chaff_round_remaining <= 0:
					_chaff_round_active = false
					_chaff_interval_timer = 5.0
			else:
				var left := int(_chaff.call("get_remaining_charges", _chaff_owner))
				if left <= 0:
					_chaff_round_active = false
					_chaff_interval_timer = 5.0
				else:
					_chaff_release_timer = 0.05


# ---------------------------------------------------------------------------
# Debug snapshot (for AI debug HUD / deterministic tests)
# ---------------------------------------------------------------------------

func get_debug_snapshot() -> Dictionary:
	return {
		"difficulty": get_difficulty_name(),
		"state": STATE_NAMES[state],
		"pending_state": STATE_NAMES[_pending_state] if _pending_state >= 0 else "-",
		"pending_remaining": _pending_remaining,
		"defense_pending": _defense_pending,
		"defense_pending_remaining": _defense_pending_remaining,
		"defense_mode": _defense_mode if state == BigState.MISSILE_DEFENSE else "-",
		"gunfight_started": _gunfight_started,
		"visual_active": _visual_active,
		"own_lock": _own_lock,
		"ghost_active": _ghost_active,
		"white_warning": _white_warning,
		"red_warning_count": _red_warnings.size(),
		"defense_warning_count": _defense_warning_ids().size(),
		"highest_warning": _highest_priority_warning_id(),
		"ammo": int(enemy.get("missile_count")),
		"effective_missiles": _effective_missile_count(),
		"own_approach": _own_approach,
		"preferred_low_km": pref_low_km,
		"preferred_high_km": pref_high_km,
		"escape_distance_km": _escape_distance_km,
		"escape_selection_distance_km": _escape_distance_km * AIMath.ESCAPE_SELECTION_RATIO,
		"safe_escape_seconds": _safe_escape_seconds,
		"gun_bite": _gun_bite,
		"gun_error_deg": rad_to_deg(_gun_error_rad),
		"gun_error_shrink": _gun_error_shrink,
		"gun_heat_allowed": _gun_heat_allowed,
		"side_on": _side_on_active,
		"control_distance": _control_distance_active,
		"chaff_round_active": _chaff_round_active,
		"chaff_round_remaining": _chaff_round_remaining,
		"last_known_kind": _last_known_kind,
		"hint_timer": _hint_timer,
	}
