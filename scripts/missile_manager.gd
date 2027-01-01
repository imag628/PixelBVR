extends Node2D

## Owns all in-flight player missiles, handles Space firing and reports the
## alive missile list to the minimap HUD.

const MissileScript = preload("res://scripts/missile.gd")
const DEBUG_MODE_NAMES := ["DATALINK", "STRAIGHT", "INS-SRCH", "ACTIVE", "NO LOCK"]

signal missile_fired(missile: Node2D)

@export var player_path: NodePath
@export var tracker_path: NodePath
@export var enemy_path: NodePath
@export var particle_field_path: NodePath
@export var weapon_state_path: NodePath
@export var chaff_field_path: NodePath
@export var trail_rate: float = 25.0

var _player: Node2D
var _tracker: Node
var _enemy: Node2D
var _particle_field: Node
var _weapon_state: Node
var _chaff_field: Node
var _missiles: Array[Node2D] = []
var _cooldown: float = 0.0
var _missile_id: String = "aim_120d"
## Set by MatchController for Debug -> RADAR TEST and formal Classic/Quickstart
## single-player. When present, launches bind to the current level-4 target and
## each missile receives per-target datalink from the new RadarSystem; AI VS AI,
## LAN and local PvP keep the legacy tracker.
var _new_radar: Node
## Compatibility for the shared-world PvP P2 HUD (EnemyMissileReadout). P2's
## incoming missiles live in P1's normal MissileManager, so it must expose the
## same read-only debug queries as EnemyMissileManager.
var _last_missile: Node2D = null
var _last_terminal_status: String = "NONE"
var _has_last_launch: bool = false
var _last_quality: float = 1.0


func _ready() -> void:
	GameSettings.ensure_actions()
	_player = get_node_or_null(player_path) as Node2D
	_tracker = get_node_or_null(tracker_path)
	_enemy = get_node_or_null(enemy_path) as Node2D
	_particle_field = get_node_or_null(particle_field_path)
	_weapon_state = get_node_or_null(weapon_state_path)
	_chaff_field = get_node_or_null(chaff_field_path)
	var aircraft_id := str(_player.get("aircraft_id")) if _player != null else GameConfig.DEFAULT_AIRCRAFT_ID
	_missile_id = GameConfig.get_missile_id_for_aircraft(aircraft_id)
	if _player == null or _tracker == null or _enemy == null or not bool(_player.get("alive")):
		push_warning("MissileManager: missing player, tracker or enemy node")


func use_new_radar(radar: Node) -> void:
	_new_radar = radar


func _physics_process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)
	if _player == null or _tracker == null or _enemy == null:
		return
	var manual_control := not bool(_player.get("ai_controlled"))
	if manual_control and (Input.is_action_pressed("fire") or TouchInputState.fire_held) and _cooldown <= 0.0 and _is_missile_selected():
		_try_fire()


func try_fire_ai(target_override: Node2D = null) -> bool:
	## Symmetric AI entry point: ignores the manual weapon selector and uses the
	## normal cooldown, missile consumption, lock/datalink launch sequence.
	if _cooldown > 0.0 or _player == null or _tracker == null or _enemy == null:
		return false
	if not bool(_player.get("alive")):
		return false
	return _try_fire(target_override)


func get_ai_launch_cooldown_remaining() -> float:
	return _cooldown


func _is_missile_selected() -> bool:
	# Missing selector is treated as the default missile selection.
	return _weapon_state == null or not is_instance_valid(_weapon_state) or bool(_weapon_state.call("is_missile_selected"))


func _try_fire(target_override: Node2D = null) -> bool:
	if (
		target_override != null
		and is_instance_valid(target_override)
		and not str(_player.get("team_id")).is_empty()
		and str(target_override.get("team_id")) == str(_player.get("team_id"))
	):
		return false
	if not _player.call("consume_missile"):
		return false
	var missile: Node2D = MissileScript.new()
	add_child(missile)
	var config := GameConfig.get_missile(_missile_id)
	missile.apply_config(config)
	var visual: Dictionary = config.get("visual", {})
	var tracker: Node = _tracker
	var target: Node2D = _enemy
	if _new_radar != null and is_instance_valid(_new_radar):
		tracker = _new_radar
		if target_override != null and is_instance_valid(target_override):
			target = target_override
		else:
			target = _new_radar.call("get_fourth_target") as Node2D
	missile.setup(
		_player,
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
	_last_terminal_status = "ACTIVE"
	_last_quality = float(missile.get("quality_roll"))
	_cooldown = GameConfig.MISSILE_LAUNCH_COOLDOWN_SECONDS
	missile_fired.emit(missile)
	return true


func _on_missile_finished(hit_target: bool, missile: Node2D) -> void:
	if missile == _last_missile:
		_last_terminal_status = "HIT" if hit_target else "ENDED"
		_last_missile = null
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


func get_debug_status() -> String:
	if _last_missile != null and is_instance_valid(_last_missile) and bool(_last_missile.get("alive")):
		var mode := int(_last_missile.get("mode"))
		if mode >= 0 and mode < DEBUG_MODE_NAMES.size():
			return DEBUG_MODE_NAMES[mode]
		return "UNKNOWN"
	return _last_terminal_status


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
