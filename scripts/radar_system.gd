extends Node

## Player-facing multi-target radar (new radar design).
##
## Mounted for the player in Debug -> RADAR TEST and formal Classic/Quickstart
## single-player. AI VS AI, LAN and local PvP still use
## FlightController.radar_locked + TargetTracker until the multi-target AI and
## networking rules are ready.
##
## State per enemy:
##   observed (level 1) -> tracked (level 2) via margin >= 0 for 2 s
##   tracked -> observed when margin < 0 for 3 s
##   cursor (level 3) and locked (level 4) are player choices on tracked targets.
## Leaving the cone keeps a target alive for TOLERANCE_SECONDS (timers keep
## running); after that it becomes a fading GHOST carrying its last level.

const LEVEL_OBSERVED := 1
const LEVEL_TRACKED := 2
const LEVEL_CURSOR := 3
const LEVEL_LOCKED := 4

const DEFAULT_TRACK_SECONDS := 2.0
const DEFAULT_DROP_SECONDS := 3.0
const TOLERANCE_SECONDS := 1.0
const GHOST_SECONDS := 5.0

const DV_REQ_START_KM := 1.0
const DEFAULT_DV_REQ_MIN_KMH := 20.0
const DEFAULT_DV_REQ_MAX_KMH := 300.0
const DV_REQ_CURVE_POWER := 3.0
const CHAFF_WINDOW_HALF_ANGLE_DEG := 7.5
const EPSILON := 0.000001

## Owner aircraft relative to this RadarSystem's parent (default player).
## Extra enemy test instances override this; the player-facing instance keeps
## the original path and receives Q/X input.
@export var player_path: NodePath = NodePath("../PlayerFighter")
@export var accept_input: bool = true
## RADAR TEST enemy test emitters use this fallback driver: after the target
## becomes tracked (level 2), automatically lock it as level 4. Real enemy AI
## will replace this later; the player-facing radar leaves it false.
@export var auto_lock_when_tracked: bool = false

var _player: Node2D
var _radar: Node2D
var _chaff: Node
var _entries: Array[Dictionary] = []
var _ghosts: Array[Dictionary] = []
var _cursor_target: Node2D
var _locked_target: Node2D
var _time: float = 0.0
var _next_serial: int = 1


func _ready() -> void:
	GameSettings.ensure_actions()
	var world := get_parent()
	if world != null:
		_player = get_node_or_null(player_path) as Node2D
		if _player == null:
			_player = world.get_node_or_null("PlayerFighter") as Node2D
		_chaff = world.get_node_or_null("ChaffField")
	if _player != null:
		_radar = _player.get_node_or_null("Radar") as Node2D
	if _player == null or _radar == null:
		push_warning("RadarSystem: missing player or Radar node")
	set_process_unhandled_input(accept_input)


func set_targets(targets: Array) -> void:
	_entries.clear()
	_ghosts.clear()
	_cursor_target = null
	_locked_target = null
	_time = 0.0
	_next_serial = 1
	for raw in targets:
		var target := raw as Node2D
		if target == null or not is_instance_valid(target):
			continue
		_entries.append({
			"target": target,
			"target_id": int(target.get_instance_id()),
			"serial": _next_serial,
			"ghosted": false,
			"in_cone": false,
			"seen_inside": false,
			"has_left_cone": false,
			"outside_timer": 0.0,
			"tracked": false,
			"upgrade_timer": 0.0,
			"low_timer": 0.0,
			"became_tracked_at": -1.0,
			"margin": -1.0,
			"delta_v": 0.0,
			"required_dv": _required_dv_min_kmh(),
			"rcs_quality": 1.0,
			"chaff_factor": 1.0,
			"distance_km": 0.0,
			"bearing_rad": 0.0,
			"last_known_position": target.global_position,
			"last_known_velocity_kmh": Vector2.ZERO,
		})
		_next_serial += 1


func _unhandled_input(event: InputEvent) -> void:
	if get_tree() == null or get_tree().paused:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.is_action_pressed("radar_cycle"):
		get_viewport().set_input_as_handled()
		cycle_cursor()
	elif event.is_action_pressed("radar_lock"):
		get_viewport().set_input_as_handled()
		toggle_lock()


func cycle_cursor() -> void:
	var tracked: Array[Dictionary] = _tracked_entries()
	if tracked.is_empty():
		_cursor_target = null
		return
	var current := _entry_for_target(_cursor_target)
	if current.is_empty():
		_select_initial_cursor()
		return
	var from_bearing := float(current["bearing_rad"])
	var best: Dictionary = {}
	var best_delta := INF
	for entry in tracked:
		if entry["target"] == current["target"]:
			continue
		var delta := fposmod(float(entry["bearing_rad"]) - from_bearing, TAU)
		if delta <= EPSILON:
			delta = TAU
		if delta < best_delta - EPSILON or (
			absf(delta - best_delta) <= EPSILON
			and (best.is_empty() or int(entry["serial"]) < int(best["serial"]))
		):
			best = entry
			best_delta = delta
	if best.is_empty():
		# Only the current target is selectable.
		_cursor_target = current["target"]
	else:
		_cursor_target = best["target"]


func toggle_lock() -> void:
	var cursor := _entry_for_target(_cursor_target)
	if cursor.is_empty() or not bool(cursor["tracked"]):
		return
	if _locked_target == cursor["target"]:
		_locked_target = null
	else:
		_locked_target = cursor["target"]


func get_cursor_target() -> Node2D:
	return _cursor_target


func get_fourth_target() -> Node2D:
	return _locked_target


## AI drivers use only levels 1/2/4 (no cursor step): directly lock a tracked
## target as level 4, or clear the lock without touching the player's cursor.
func ai_lock_target(target: Node2D) -> bool:
	if target == null:
		_locked_target = null
		return true
	var entry := _entry_for_target(target)
	if entry.is_empty() or not bool(entry["tracked"]) or bool(entry["ghosted"]):
		return false
	_locked_target = target
	return true


func ai_unlock_target() -> void:
	_locked_target = null


func get_target_level(target: Node2D) -> int:
	var entry := _entry_for_target(target)
	if entry.is_empty() or bool(entry["ghosted"]) or not bool(entry["seen_inside"]) and not bool(entry["in_cone"]):
		return 0
	return _effective_level(entry)


## Carrier datalink for a missile that was launched on this target. Each missile
## keeps its own bound target; the current fourth-target selection is only the
## launch binding. Datalink remains available while the bound target is a live
## tracked radar entry (level >= 2, including the 1 s exit tolerance). Changing
## the cursor/fourth lock to another target does not cut datalink to a target
## that is still tracked. Dropping below tracking / becoming GHOST / dying ends
## it; the missile then follows its own seeker rules and never rejoins carrier
## datalink (legacy one-way rule).
func is_datalink_available_for(target: Node2D) -> bool:
	var entry := _entry_for_target(target)
	return not entry.is_empty() and bool(entry["tracked"]) and not bool(entry["ghosted"])


## Per-target midcourse estimate used by a datalink missile. In coverage it is
## live target state; during the 1 s exit tolerance it is the last measured
## state extrapolated at constant velocity, not the target's hidden live state.
func get_datalink_estimate_for(target: Node2D) -> Dictionary:
	if not is_datalink_available_for(target):
		return {}
	var entry := _entry_for_target(target)
	if entry.is_empty():
		return {}
	if bool(entry["in_cone"]):
		return {
			"position": target.global_position,
			"velocity_kmh": _target_velocity(target),
		}
	var velocity: Vector2 = entry["last_known_velocity_kmh"]
	var velocity_world_px_s := velocity * (GameUnits.PIXELS_PER_KM / 3600.0)
	return {
		"position": (entry["last_known_position"] as Vector2) + velocity_world_px_s * float(entry["outside_timer"]),
		"velocity_kmh": velocity,
	}


## All live aircraft this radar owns, for an unbound missile's autonomous first
## acquisition. The seeker handles range/angle itself; this list is not a lock.
func get_seeker_targets() -> Array[Node2D]:
	var result: Array[Node2D] = []
	for entry in _entries:
		var target := entry["target"] as Node2D
		if target != null and is_instance_valid(target) and bool(target.get("alive")):
			result.append(target)
	return result


func get_search_half_angle_rad() -> float:
	if _radar == null:
		return deg_to_rad(60.0)
	return deg_to_rad(float(_radar.get("search_half_angle_deg")))


func _required_dv_min_kmh() -> float:
	if _radar == null:
		return DEFAULT_DV_REQ_MIN_KMH
	return maxf(float(_radar.get("required_dv_min_kmh")), 0.0)


func _required_dv_max_kmh() -> float:
	if _radar == null:
		return DEFAULT_DV_REQ_MAX_KMH
	return maxf(float(_radar.get("required_dv_max_kmh")), _required_dv_min_kmh())


func _track_seconds() -> float:
	if _radar == null:
		return DEFAULT_TRACK_SECONDS
	return maxf(float(_radar.get("track_seconds")), 0.001)


func _drop_seconds() -> float:
	if _radar == null:
		return DEFAULT_DROP_SECONDS
	return maxf(float(_radar.get("drop_seconds")), 0.001)


func _physics_process(delta: float) -> void:
	if _player == null or _radar == null or not is_instance_valid(_player):
		return
	if not bool(_player.get("alive")):
		_cursor_target = null
		_locked_target = null
		return
	if delta <= 0.0:
		return
	_time += delta
	_update_ghosts(delta)
	for entry in _entries.duplicate():
		if _entries.has(entry):
			_update_entry(entry, delta)
	# New tracked targets may have been added while no cursor existed.
	if _cursor_target == null:
		_select_initial_cursor()
	else:
		var cursor_entry := _entry_for_target(_cursor_target)
		if cursor_entry.is_empty() or not bool(cursor_entry["tracked"]):
			_cursor_target = null
			_select_initial_cursor()
	if _locked_target != null:
		var locked_entry := _entry_for_target(_locked_target)
		if locked_entry.is_empty() or not bool(locked_entry["tracked"]):
			_locked_target = null
	if auto_lock_when_tracked and _locked_target == null and _cursor_target != null:
		var auto_entry := _entry_for_target(_cursor_target)
		if not auto_entry.is_empty() and bool(auto_entry["tracked"]):
			_locked_target = _cursor_target


func _update_entry(entry: Dictionary, delta: float) -> void:
	var target := entry["target"] as Node2D
	if target == null or not is_instance_valid(target) or not bool(target.get("alive")):
		_invalidate_entry(entry, false)
		return
	var target_position: Vector2 = target.global_position
	var target_velocity := _target_velocity(target)
	var inside: bool = bool(_radar.call("is_point_in_search_cone", target_position))
	if bool(entry["ghosted"]):
		if not inside:
			return
		entry["ghosted"] = false
	var was_inside: bool = bool(entry["in_cone"])
	if inside:
		if not was_inside:
			# Re-entering cancels that target's old fading GHOST (old rule:
			# re-acquisition removes the ghost immediately).
			_remove_ghost_for_target_id(int(entry["target_id"]))
		if not was_inside and bool(entry["has_left_cone"]):
			# Re-entry always restarts from level 1, even when the target came
			# back during the one-second tolerance.
			_drop_tracking(entry)
		entry["in_cone"] = true
		entry["seen_inside"] = true
		entry["has_left_cone"] = false
		entry["outside_timer"] = 0.0
		entry["last_known_position"] = target_position
		entry["last_known_velocity_kmh"] = target_velocity
	else:
		entry["in_cone"] = false
		if not bool(entry["seen_inside"]):
			return
		if was_inside:
			entry["has_left_cone"] = true
			entry["outside_timer"] = 0.0
		entry["outside_timer"] = float(entry["outside_timer"]) + delta
		entry["last_bearing"] = _relative_bearing(target_position)
		if float(entry["outside_timer"]) >= TOLERANCE_SECONDS - EPSILON:
			_invalidate_entry(entry, true)
			return

	var distance_km: float = _player.global_position.distance_to(target_position) / GameUnits.PIXELS_PER_KM
	entry["distance_km"] = distance_km
	entry["bearing_rad"] = _relative_bearing(target_position)
	entry["last_bearing"] = entry["bearing_rad"]
	var delta_v := 0.0
	var to_target := target_position - _player.global_position
	if not to_target.is_zero_approx():
		delta_v = absf(target_velocity.dot(to_target.normalized()))
	entry["delta_v"] = delta_v
	var search_range_km := maxf(float(_radar.get("search_range_km")), 1.0)
	var span := maxf(search_range_km - DV_REQ_START_KM, 0.0001)
	var x := clampf((distance_km - DV_REQ_START_KM) / span, 0.0, 1.0)
	var required_min := _required_dv_min_kmh()
	var required_max := _required_dv_max_kmh()
	var required_base := required_min + (required_max - required_min) * pow(x, DV_REQ_CURVE_POWER)
	var chaff_factor := 1.0
	if _chaff != null and is_instance_valid(_chaff) and _chaff.has_method("get_target_chaff_factor"):
		chaff_factor = clampf(float(_chaff.call("get_target_chaff_factor", _player.global_position, target_position)), 0.0001, 1.0)
	var rcs_quality := 1.0
	var raw_rcs = target.get("rcs")
	if raw_rcs != null:
		rcs_quality = clampf(float(raw_rcs), 0.05, 5.0)
	var required := required_base / (chaff_factor * rcs_quality)
	var margin := delta_v - required
	entry["chaff_factor"] = chaff_factor
	entry["rcs_quality"] = rcs_quality
	entry["required_dv"] = required
	entry["margin"] = margin

	if not bool(entry["tracked"]):
		if margin >= -EPSILON:
			entry["upgrade_timer"] = float(entry["upgrade_timer"]) + delta
			if float(entry["upgrade_timer"]) >= _track_seconds() - EPSILON:
				entry["tracked"] = true
				entry["upgrade_timer"] = 0.0
				entry["low_timer"] = 0.0
				entry["became_tracked_at"] = _time
		else:
			entry["upgrade_timer"] = 0.0
	else:
		if margin < -EPSILON:
			entry["low_timer"] = float(entry["low_timer"]) + delta
			if float(entry["low_timer"]) >= _drop_seconds() - EPSILON:
				_drop_tracking(entry)
		else:
			entry["low_timer"] = 0.0


func _drop_tracking(entry: Dictionary) -> void:
	var target := entry["target"] as Node2D
	var was_cursor := _cursor_target == target
	var was_locked := _locked_target == target
	entry["tracked"] = false
	entry["upgrade_timer"] = 0.0
	entry["low_timer"] = 0.0
	entry["became_tracked_at"] = -1.0
	if was_locked:
		_locked_target = null
	if was_cursor:
		_cursor_target = null
		_select_next_clockwise(float(entry.get("last_bearing", 0.0)))


func _update_ghosts(delta: float) -> void:
	for index in range(_ghosts.size() - 1, -1, -1):
		var ghost: Dictionary = _ghosts[index]
		ghost["age"] = float(ghost["age"]) + delta
		if float(ghost["age"]) >= GHOST_SECONDS - EPSILON:
			_ghosts.remove_at(index)
		else:
			_ghosts[index] = ghost


func _invalidate_entry(entry: Dictionary, make_ghost: bool) -> void:
	var target := entry["target"] as Node2D
	var was_cursor := _cursor_target == target
	var was_locked := _locked_target == target
	var last_level := _effective_level(entry) if bool(entry["tracked"]) else LEVEL_OBSERVED
	if make_ghost and not bool(entry["ghosted"]):
		_ghosts.append({
			"target_id": int(entry["target_id"]),
			"target": target,
			"level": last_level,
			"is_cursor": was_cursor,
			"locked": was_locked,
			"position": entry["last_known_position"],
			"distance_km": _player.global_position.distance_to(entry["last_known_position"]) / GameUnits.PIXELS_PER_KM,
			"age": 0.0,
			"serial": int(entry["serial"]),
			"target_name": _model_name(entry["target"]),
		})
		entry["ghosted"] = true
		entry["tracked"] = false
		entry["in_cone"] = false
		entry["has_left_cone"] = true
		entry["outside_timer"] = 0.0
		entry["upgrade_timer"] = 0.0
		entry["low_timer"] = 0.0
		entry["became_tracked_at"] = -1.0
		if was_locked:
			_locked_target = null
		if was_cursor:
			_cursor_target = null
			_select_next_clockwise(float(entry.get("last_bearing", 0.0)))
		return
	_remove_ghost_for_target_id(int(entry["target_id"]))
	if was_locked:
		_locked_target = null
	if was_cursor:
		_cursor_target = null
	_entries.erase(entry)
	if was_cursor:
		_select_next_clockwise(float(entry.get("last_bearing", 0.0)))


func _remove_ghost_for_target_id(target_id: int) -> void:
	for index in range(_ghosts.size() - 1, -1, -1):
		if int(_ghosts[index].get("target_id", 0)) == target_id:
			_ghosts.remove_at(index)


func _select_initial_cursor() -> void:
	var best: Dictionary = {}
	var best_time := INF
	var best_clockwise := INF
	for entry in _tracked_entries():
		var tracked_at := float(entry["became_tracked_at"])
		var clockwise := fposmod(float(entry["bearing_rad"]), TAU)
		# A tiny negative bearing (zero-ish centre target) must sort at 0 deg,
		# not at TAU just below a full turn.
		if clockwise >= TAU - 0.0001:
			clockwise = 0.0
		if (
			tracked_at < best_time - EPSILON
			or (
				absf(tracked_at - best_time) <= EPSILON
				and (
					clockwise < best_clockwise - EPSILON
					or (
						absf(clockwise - best_clockwise) <= EPSILON
						and (best.is_empty() or int(entry["serial"]) < int(best["serial"]))
					)
				)
			)
		):
			best = entry
			best_time = tracked_at
			best_clockwise = clockwise
	_cursor_target = best["target"] if not best.is_empty() else null


func _select_next_clockwise(from_bearing: float) -> void:
	var best: Dictionary = {}
	var best_delta := INF
	for entry in _tracked_entries():
		var delta := fposmod(float(entry["bearing_rad"]) - from_bearing, TAU)
		if delta <= EPSILON:
			delta = TAU
		if delta < best_delta - EPSILON or (
			absf(delta - best_delta) <= EPSILON
			and (best.is_empty() or int(entry["serial"]) < int(best["serial"]))
		):
			best = entry
			best_delta = delta
	_cursor_target = best["target"] if not best.is_empty() else null


func _tracked_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in _entries:
		if bool(entry["tracked"]):
			var target := entry["target"] as Node2D
			if target != null and is_instance_valid(target) and bool(target.get("alive")):
				result.append(entry)
	return result


func _entry_for_target(target: Node2D) -> Dictionary:
	if target == null:
		return {}
	for entry in _entries:
		if entry["target"] == target:
			if is_instance_valid(target) and bool(target.get("alive")):
				return entry
			return {}
	return {}


func _effective_level(entry: Dictionary) -> int:
	if not bool(entry["tracked"]):
		return LEVEL_OBSERVED
	if _locked_target == entry["target"]:
		return LEVEL_LOCKED
	if _cursor_target == entry["target"]:
		return LEVEL_CURSOR
	return LEVEL_TRACKED


func _relative_bearing(world_position: Vector2) -> float:
	if _player == null:
		return 0.0
	var to_point := world_position - _player.global_position
	if to_point.is_zero_approx():
		return 0.0
	var forward := Vector2.UP.rotated(_player.global_rotation)
	return wrapf(forward.angle_to(to_point), -PI, PI)


func _target_velocity(target: Node2D) -> Vector2:
	if target.has_method("get_velocity_vector_kmh"):
		return target.call("get_velocity_vector_kmh")
	return Vector2.ZERO


func _model_name(target) -> String:
	if target == null or not is_instance_valid(target):
		return ""
	var aircraft_id := str(target.get("aircraft_id"))
	if aircraft_id.is_empty():
		aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	var aircraft := GameConfig.get_aircraft(aircraft_id)
	return str(aircraft.get("display_name", aircraft_id))


## Atomic snapshots for HUD/minimap: every valid radar target plus every GHOST.
func get_snapshots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in _entries:
		var target := entry["target"] as Node2D
		if target == null or not is_instance_valid(target) or not bool(target.get("alive")):
			continue
		if bool(entry["ghosted"]):
			continue
		if not bool(entry["seen_inside"]) and not bool(entry["in_cone"]):
			continue
		var level := _effective_level(entry)
		result.append({
			"ghost": false,
			"target": target,
			"level": level,
			"is_cursor": _cursor_target == target,
			"locked": _locked_target == target,
			"tracked": bool(entry["tracked"]),
			"in_cone": bool(entry["in_cone"]),
			"bearing_rad": float(entry["bearing_rad"]),
			"position": target.global_position,
			"distance_km": float(entry["distance_km"]),
			"alpha": 1.0,
			"margin": float(entry["margin"]),
			"delta_v": float(entry["delta_v"]),
			"required_dv": float(entry["required_dv"]),
			"rcs_quality": float(entry.get("rcs_quality", 1.0)),
			"chaff_factor": float(entry["chaff_factor"]),
			"target_name": _model_name(target),
			"serial": int(entry["serial"]),
		})
	for ghost in _ghosts:
		var age := float(ghost["age"])
		var alpha := clampf(1.0 - age / GHOST_SECONDS, 0.0, 1.0)
		if alpha <= EPSILON:
			continue
		var ghost_position: Vector2 = ghost["position"]
		result.append({
			"ghost": true,
			"target": ghost.get("target", null),
			"level": int(ghost["level"]),
			"is_cursor": bool(ghost["is_cursor"]),
			"locked": bool(ghost["locked"]),
			"tracked": int(ghost["level"]) >= LEVEL_TRACKED,
			"in_cone": false,
			"bearing_rad": _relative_bearing(ghost_position),
			"position": ghost_position,
			"distance_km": _player.global_position.distance_to(ghost_position) / GameUnits.PIXELS_PER_KM,
			"alpha": alpha,
			"ghost_age": age,
			"margin": 0.0,
			"delta_v": 0.0,
			"required_dv": 0.0,
			"rcs_quality": 1.0,
			"chaff_factor": 1.0,
			"target_name": str(ghost.get("target_name", "")),
			"serial": int(ghost["serial"]),
		})
	return result


## Text readout selection: active fourth -> fourth ghost -> active cursor ->
## cursor ghost. Only a level-4 snapshot may expose the aircraft model name.
func get_display_snapshot() -> Dictionary:
	var chosen: Dictionary = {}
	# 1. Active fourth target.
	var locked_entry := _entry_for_target(_locked_target)
	if not locked_entry.is_empty():
		chosen = _active_display_dict(locked_entry)
	else:
		# 2. A fourth-target ghost keeps its fading distance/model line.
		chosen = _newest_ghost_snapshot(func(item): return int(item["level"]) == LEVEL_LOCKED)
		if chosen.is_empty():
			var cursor_entry := _entry_for_target(_cursor_target)
			if not cursor_entry.is_empty():
				# 3. Active cursor.
				chosen = _active_display_dict(cursor_entry)
			else:
				# 4. Cursor ghost (last level 3) when no valid cursor remains.
				chosen = _newest_ghost_snapshot(func(item): return int(item["level"]) == LEVEL_CURSOR)
	if chosen.is_empty():
		return {"visible": false, "alpha": 0.0, "level": 0, "target_name": ""}
	return chosen


func _active_display_dict(entry: Dictionary) -> Dictionary:
	var target := entry["target"] as Node2D
	var level := _effective_level(entry)
	return {
		"visible": true,
		"ghost": false,
		"level": level,
		"position": target.global_position,
		"alpha": 1.0,
		"target_name": _model_name(target) if level == LEVEL_LOCKED else "",
		"serial": int(entry["serial"]),
	}


func _newest_ghost_snapshot(predicate: Callable) -> Dictionary:
	var chosen: Dictionary = {}
	for ghost in _ghosts:
		if not bool(predicate.call(ghost)):
			continue
		if chosen.is_empty() or int(ghost["serial"]) > int(chosen["serial"]):
			chosen = ghost
	if chosen.is_empty():
		return {}
	var age := float(chosen["age"])
	var alpha := clampf(1.0 - age / GHOST_SECONDS, 0.0, 1.0)
	if alpha <= EPSILON:
		return {}
	return {
		"visible": true,
		"ghost": true,
		"level": int(chosen["level"]),
		"position": chosen["position"],
		"alpha": alpha,
		"target_name": str(chosen.get("target_name", "")) if int(chosen["level"]) == LEVEL_LOCKED else "",
		"ghost_age": age,
		"serial": int(chosen["serial"]),
	}
