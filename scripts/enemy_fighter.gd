extends "res://scripts/flight_controller.gd"

## AI-controlled enemy fighter. It uses the exact same FlightController physics
## as the player (aerodynamics, lift limit, deep stall, throttle rate, boundary
## rules) and only receives control intents from EnemyAI. It also exposes the
## nose-radar lock/tracker interface that enemy missiles and the RWR use.

@export var player_path: NodePath
@export var ai_enabled: bool = true
@export_range(0, 3, 1) var ai_difficulty_index: int = 1
## 0 = randomize per run; non-zero gives deterministic delay/cycle/error draws.
@export var ai_seed: int = 0

var radar_locked: bool = false
## MissileScript tracker interface: 1 while locked, 0 otherwise.
var state: int = 0
var target_in_cone: bool = false
var _player: Node2D
var _outside_timer: float = 0.0
var _last_known_position: Vector2 = Vector2.ZERO
var _last_known_velocity_kmh: Vector2 = Vector2.ZERO
var ai_controller: Node


func _ready() -> void:
	_apply_cmdline_overrides()
	ai_controlled = true
	debug_loadout_hotkeys = false
	super._ready()
	_player = get_node_or_null(player_path) as Node2D
	if _player == null:
		push_warning("EnemyFighter: missing player node")
	if ai_enabled:
		var ai_script = load("res://scripts/enemy_ai.gd")
		if ai_script != null:
			ai_controller = ai_script.new()
			ai_controller.name = "EnemyAI"
			add_child(ai_controller)
			ai_controller.call("setup", self, _player)


func _apply_cmdline_overrides() -> void:
	ai_difficulty_index = clampi(GameConfig.selected_ai_difficulty_index, 0, 3)
	var args: Array = []
	args.append_array(OS.get_cmdline_args())
	args.append_array(OS.get_cmdline_user_args())
	for arg in args:
		var text := str(arg)
		if text.begins_with("--ai-difficulty="):
			var name := text.get_slice("=", 1).strip_edges().to_lower()
			var names := ["arcade", "realistic", "fullsim", "expower"]
			var idx := names.find(name)
			if idx >= 0:
				ai_difficulty_index = idx
		elif text.begins_with("--ai-seed="):
			ai_seed = int(text.get_slice("=", 1))


func _physics_process(delta: float) -> void:
	if not alive:
		return
	if ai_controller != null and is_instance_valid(ai_controller):
		ai_controller.call("tick", delta)
	# AI tick may have set the control intents. Use the shared flight physics.
	super._physics_process(delta)
	_update_radar_lock(delta)


func _update_radar_lock(delta: float) -> void:
	var radar := get_node_or_null("Radar")
	if not alive or _player == null or radar == null or not bool(_player.get("alive")):
		radar_locked = false
		state = 0
		target_in_cone = false
		_outside_timer = 0.0
		return
	var inside := bool(radar.call("is_point_in_search_cone", _player.global_position))
	target_in_cone = inside
	if inside:
		radar_locked = true
		state = 1
		_outside_timer = 0.0
		_last_known_position = _player.global_position
		_last_known_velocity_kmh = _player_velocity_kmh()
	elif radar_locked:
		_outside_timer += delta
		if _outside_timer >= GameConfig.RADAR_LOCK_TOLERANCE_SECONDS:
			radar_locked = false
			state = 0
			_outside_timer = 0.0


func get_velocity_vector_kmh() -> Vector2:
	return Vector2.UP.rotated(global_rotation) * speed_kmh


func _player_velocity_kmh() -> Vector2:
	if _player != null and _player.has_method("get_velocity_vector_kmh"):
		return _player.call("get_velocity_vector_kmh")
	return Vector2.ZERO


func get_lock_estimate() -> Dictionary:
	if not radar_locked or _player == null:
		return {}
	if target_in_cone:
		return {"position": _player.global_position, "velocity_kmh": _player_velocity_kmh()}
	var velocity_world_px_s: Vector2 = _last_known_velocity_kmh * (GameUnits.PIXELS_PER_KM / 3600.0)
	return {
		"position": _last_known_position + velocity_world_px_s * _outside_timer,
		"velocity_kmh": _last_known_velocity_kmh,
	}


func destroy_aircraft() -> void:
	if not alive:
		return
	super.destroy_aircraft()
	radar_locked = false
	state = 0
	target_in_cone = false
	_outside_timer = 0.0
