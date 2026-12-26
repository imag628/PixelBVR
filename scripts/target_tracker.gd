extends Node

## Player-radar tracking for the 1v1 test setup.
## LOCKED: target in the 40 km / +/-60 degree cone.
## The lock survives up to 1 s outside the cone (last valid state is extrapolated).
## GHOST: after that second, display the last observed position while it fades
## linearly over 5 s. Re-entering the cone cancels the ghost and re-locks at once.

enum State { NONE, LOCKED, GHOST }

@export var player_path: NodePath
@export var enemy_path: NodePath

var state: int = State.NONE
var target_in_cone: bool = false
var outside_timer: float = 0.0

var last_known_position: Vector2 = Vector2.ZERO
var last_known_velocity_kmh: Vector2 = Vector2.ZERO
var ghost_position: Vector2 = Vector2.ZERO
var ghost_velocity_kmh: Vector2 = Vector2.ZERO
var ghost_age: float = 0.0

var _player: Node2D
var _radar: Node2D
var _enemy: Node2D


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node2D
	_enemy = get_node_or_null(enemy_path) as Node2D
	if _player != null:
		_radar = _player.get_node_or_null("Radar") as Node2D
	if _player == null or _enemy == null or _radar == null or not bool(_player.get("alive")):
		push_warning("TargetTracker: missing player, Radar or enemy node")
	if _enemy != null and _enemy.has_signal("destroyed"):
		# Clear the lock in the same call that destroys the target. Without this
		# the state stayed LOCKED until the next physics tick, while
		# get_display_position() already refused to return a dead target's
		# position; the HUD then drew one frame toward world origin.
		_enemy.connect("destroyed", Callable(self, "_on_enemy_destroyed"))


func _on_enemy_destroyed(_world_position: Vector2) -> void:
	state = State.NONE
	target_in_cone = false
	outside_timer = 0.0
	ghost_age = 0.0


func _physics_process(delta: float) -> void:
	if _player == null or _enemy == null or _radar == null:
		state = State.NONE
		return
	if not bool(_enemy.get("alive")):
		state = State.NONE
		target_in_cone = false
		outside_timer = 0.0
		ghost_age = 0.0
		return

	var target_pos: Vector2 = _enemy.global_position
	var inside: bool = bool(_radar.call("is_point_in_search_cone", target_pos))
	target_in_cone = inside

	if inside:
		last_known_position = target_pos
		last_known_velocity_kmh = _enemy_velocity_kmh()
		outside_timer = 0.0
		ghost_age = 0.0
		state = State.LOCKED
		return

	match state:
		State.LOCKED:
			outside_timer += delta
			if outside_timer >= GameConfig.RADAR_LOCK_TOLERANCE_SECONDS:
				state = State.GHOST
				ghost_age = 0.0
				ghost_position = last_known_position
				ghost_velocity_kmh = last_known_velocity_kmh
		State.GHOST:
			ghost_age += delta
			if ghost_age >= GameConfig.RADAR_GHOST_FADE_SECONDS:
				state = State.NONE
				ghost_age = 0.0


func get_display_position() -> Vector2:
	if state == State.LOCKED:
		if _enemy != null and is_instance_valid(_enemy) and bool(_enemy.get("alive")):
			return _enemy.global_position
		# Defensive fallback for a stale LOCKED state: never return Vector2.ZERO,
		# which would be interpreted as a real bearing toward the world origin.
		return last_known_position
	if state == State.GHOST:
		return ghost_position
	return Vector2.ZERO


## Atomic render-time snapshot. HUDs must use this instead of reading `state`
## and then calling get_display_position() separately, so a target destroyed
## between those steps can never produce a bogus bearing.
func get_display_snapshot() -> Dictionary:
	var enemy_alive: bool = _enemy != null and is_instance_valid(_enemy) and bool(_enemy.get("alive"))
	if not enemy_alive or state == State.NONE:
		return {
			"visible": false,
			"state": State.NONE,
			"position": Vector2.ZERO,
			"ghost_age": 0.0,
			"ghost_alpha": 0.0,
		}
	if state == State.LOCKED:
		return {
			"visible": true,
			"state": State.LOCKED,
			"position": _enemy.global_position,
			"target_name": _target_model_name(),
			"ghost_age": 0.0,
			"ghost_alpha": 0.0,
		}
	var alpha := clampf(1.0 - ghost_age / GameConfig.RADAR_GHOST_FADE_SECONDS, 0.0, 1.0)
	return {
		"visible": alpha > 0.0,
		"state": State.GHOST,
		"position": ghost_position,
		"target_name": _target_model_name(),
		"ghost_age": ghost_age,
		"ghost_alpha": alpha,
	}


func _target_model_name() -> String:
	if _enemy == null or not is_instance_valid(_enemy):
		return ""
	var aircraft_id := str(_enemy.get("aircraft_id"))
	if aircraft_id.is_empty():
		aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	var aircraft := GameConfig.get_aircraft(aircraft_id)
	return str(aircraft.get("display_name", aircraft_id))


func get_display_distance_km() -> float:
	if state == State.NONE or _player == null:
		return 0.0
	var snapshot := get_display_snapshot()
	if not bool(snapshot["visible"]):
		return 0.0
	return _player.global_position.distance_to(snapshot["position"]) / GameUnits.PIXELS_PER_KM


func get_ghost_alpha() -> float:
	if state != State.GHOST:
		return 0.0
	return clampf(1.0 - ghost_age / GameConfig.RADAR_GHOST_FADE_SECONDS, 0.0, 1.0)


## Estimate of the target used by a data-link missile while the lock is valid.
## In the 1 s out-of-cone tolerance the last measured state is extrapolated at
## constant velocity; re-entering the cone restores live data automatically.
func get_lock_estimate() -> Dictionary:
	if state != State.LOCKED or _player == null or _enemy == null or not bool(_enemy.get("alive")):
		return {}
	if target_in_cone and bool(_enemy.get("alive")):
		return {
			"position": _enemy.global_position,
			"velocity_kmh": _enemy_velocity_kmh(),
		}
	var velocity_world_px_s: Vector2 = last_known_velocity_kmh * (GameUnits.PIXELS_PER_KM / 3600.0)
	return {
		"position": last_known_position + velocity_world_px_s * outside_timer,
		"velocity_kmh": last_known_velocity_kmh,
	}


func _enemy_velocity_kmh() -> Vector2:
	if _enemy != null and _enemy.has_method("get_velocity_vector_kmh"):
		return _enemy.call("get_velocity_vector_kmh")
	return Vector2.ZERO
