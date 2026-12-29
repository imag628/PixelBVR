extends Node2D

## Enemy missile debug launcher for the fixed mock enemy. Each fresh press of
## key 5 launches one missile from the enemy: with its radar currently locked
## the missile starts in DATALINK mode; otherwise it starts in STRAIGHT_SEARCH
## and uses the normal seeker logic. Owns enemy missiles and exposes the ones
## whose own active radar currently holds the player to the RWR HUD.

signal enemy_missile_fired(missile: Node2D)
## HUD compatibility for shared-world PvP: P2's UiShake listens for the same
## missile_fired signal as the normal player missile manager.
signal missile_fired(missile: Node2D)

const MissileScript = preload("res://scripts/missile.gd")
const DEBUG_MODE_NAMES := ["DATALINK", "STRAIGHT", "INS-SRCH", "ACTIVE", "NO LOCK"]

@export var enemy_path: NodePath
@export var player_path: NodePath
@export var particle_field_path: NodePath
@export var chaff_field_path: NodePath
@export var trail_rate: float = 25.0
## The old key-5 test launcher is disabled in a formal AI match.
@export var debug_hotkey_enabled: bool = false

var _enemy: Node2D
var _player: Node2D
var _particle_field: Node
var _chaff_field: Node
var _missiles: Array[Node2D] = []
var player_hit_count: int = 0
var _last_missile: Node2D
var _last_terminal_status: String = "NONE"
var _has_last_launch: bool = false
var _last_quality: float = 1.0
var _missile_id: String = "aim_120d"
var _ai_launch_cooldown: float = 0.0
## Set by EnemyAI for new-radar AI launches: binds launched missiles to the
## AI radar's tracked/fourth target instead of legacy FlightController lock.
var _new_radar: Node


func _ready() -> void:
	_enemy = get_node_or_null(enemy_path) as Node2D
	_player = get_node_or_null(player_path) as Node2D
	_particle_field = get_node_or_null(particle_field_path)
	_chaff_field = get_node_or_null(chaff_field_path)
	var aircraft_id := str(_enemy.get("aircraft_id")) if _enemy != null else GameConfig.DEFAULT_AIRCRAFT_ID
	_missile_id = GameConfig.get_missile_id_for_aircraft(aircraft_id)
	if _enemy == null or _player == null:
		push_warning("EnemyMissileManager: missing enemy or player node")


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused or not debug_hotkey_enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo and _is_five(event):
		get_viewport().set_input_as_handled()
		_fire_enemy_missile()


func _is_five(event: InputEventKey) -> bool:
	return event.keycode == KEY_5 or event.physical_keycode == KEY_5


func _fire_enemy_missile() -> bool:
	return _launch_missile(false)


func use_new_radar(radar: Node) -> void:
	_new_radar = radar


func _physics_process(delta: float) -> void:
	if _ai_launch_cooldown > 0.0:
		_ai_launch_cooldown = maxf(0.0, _ai_launch_cooldown - delta)


## AI entry point: consumes one onboard missile, respects the global 1 s
## launch cooldown and creates a missile using the normal lock/datalink setup.
func try_fire_ai(target_override: Node2D = null) -> bool:
	if _ai_launch_cooldown > 0.0:
		return false
	if not _launch_missile(true, target_override):
		return false
	_ai_launch_cooldown = GameConfig.MISSILE_LAUNCH_COOLDOWN_SECONDS
	return true


func get_ai_launch_cooldown_remaining() -> float:
	return _ai_launch_cooldown


func _launch_missile(consume_ammo: bool, target_override: Node2D = null) -> bool:
	if _enemy == null or _player == null or not is_instance_valid(_enemy):
		return false
	if not bool(_enemy.get("alive")):
		return false
	if consume_ammo:
		if not _enemy.has_method("consume_missile") or not bool(_enemy.call("consume_missile")):
			return false
	var missile: Node2D = MissileScript.new()
	add_child(missile)
	var config := GameConfig.get_missile(_missile_id)
	missile.apply_config(config)
	var visual: Dictionary = config.get("visual", {})
	var tracker: Node = _enemy
	var target: Node2D = _player
	if _new_radar != null and is_instance_valid(_new_radar):
		tracker = _new_radar
		if target_override != null and is_instance_valid(target_override):
			target = target_override
		else:
			target = _new_radar.call("get_fourth_target") as Node2D
	missile.setup(
		_enemy,
		tracker,
		target,
		_particle_field,
		float(visual.get("trail_rate", trail_rate)),
		_chaff_field
	)
	missile.connect("finished", Callable(self, "_on_missile_finished").bind(missile))
	_missiles.append(missile)
	_last_missile = missile
	_has_last_launch = true
	_last_quality = float(missile.get("quality_roll"))
	enemy_missile_fired.emit(missile)
	missile_fired.emit(missile)
	return true


func _on_missile_finished(hit_target: bool, missile: Node2D) -> void:
	if hit_target:
		player_hit_count += 1
	if missile == _last_missile:
		_last_missile = null
		_last_terminal_status = "HIT" if hit_target else "ENDED"
	var index := _missiles.find(missile)
	if index >= 0:
		_missiles.remove_at(index)
	if is_instance_valid(missile):
		missile.queue_free()


func get_alive_missiles() -> Array[Node2D]:
	return _missiles


func get_active_radar_threats() -> Array[Node2D]:
	var threats: Array[Node2D] = []
	for missile in _missiles:
		if is_instance_valid(missile) and bool(missile.call("is_active_radar_threat")):
			threats.append(missile)
	return threats


## Snapshot used by the status-bar debug readout: the most recently launched
## enemy missile's current working mode while alive, otherwise its terminal
## state ("HIT" / "ENDED"), or "NONE" before any launch this scene.
func get_debug_status() -> String:
	if _last_missile != null and is_instance_valid(_last_missile) and bool(_last_missile.get("alive")):
		var mode := int(_last_missile.get("mode"))
		if mode >= 0 and mode < DEBUG_MODE_NAMES.size():
			return DEBUG_MODE_NAMES[mode]
		return "UNKNOWN"
	return _last_terminal_status


## Current lock-quality metrics for the last enemy missile. Quality is
## retained for the last launched missile even after it ends or
## when DV/MARGIN are unavailable ("valid": false).
func get_debug_lock_metrics() -> Dictionary:
	var metrics := {
		"valid": false,
		"has_launch": _has_last_launch,
		"quality": _last_quality,
	}
	if _last_missile != null and is_instance_valid(_last_missile) and bool(_last_missile.get("alive")):
		var live: Dictionary = _last_missile.call("get_lock_quality_metrics")
		metrics["quality"] = float(live.get("quality", _last_quality))
		_last_quality = metrics["quality"]
		if bool(live.get("valid", false)):
			metrics["valid"] = true
			metrics["delta_v"] = live["delta_v"]
			metrics["required_dv"] = live.get("required_dv", 0.0)
			metrics["margin"] = live["margin"]
			metrics["low_quality_time"] = live.get("low_quality_time", 0.0)
	return metrics
