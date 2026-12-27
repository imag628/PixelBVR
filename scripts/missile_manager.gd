extends Node2D

## Owns all in-flight player missiles, handles Space firing and reports the
## alive missile list to the minimap HUD.

const MissileScript = preload("res://scripts/missile.gd")

signal missile_fired(missile: Node2D)

@export var player_path: NodePath
@export var tracker_path: NodePath
@export var enemy_path: NodePath
@export var particle_field_path: NodePath
@export var weapon_state_path: NodePath
@export var chaff_field_path: NodePath
@export var trail_rate: float = 25.0
## Lock capability of the missile model fired here (higher is better; 100 baseline).
@export var missile_lock_capability: float = 100.0

var _player: Node2D
var _tracker: Node
var _enemy: Node2D
var _particle_field: Node
var _weapon_state: Node
var _chaff_field: Node
var _missiles: Array[Node2D] = []
var _cooldown: float = 0.0
var _missile_id: String = "aim_120d"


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


func _physics_process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)
	if _player == null or _tracker == null or _enemy == null:
		return
	var manual_control := not bool(_player.get("ai_controlled"))
	if manual_control and (Input.is_action_pressed("fire") or TouchInputState.fire_held) and _cooldown <= 0.0 and _is_missile_selected():
		_try_fire()


func try_fire_ai() -> bool:
	## Symmetric AI entry point: ignores the manual weapon selector and uses the
	## normal cooldown, missile consumption, lock/datalink launch sequence.
	if _cooldown > 0.0 or _player == null or _tracker == null or _enemy == null:
		return false
	if not bool(_player.get("alive")):
		return false
	return _try_fire()


func get_ai_launch_cooldown_remaining() -> float:
	return _cooldown


func _is_missile_selected() -> bool:
	# Missing selector is treated as the default missile selection.
	return _weapon_state == null or not is_instance_valid(_weapon_state) or bool(_weapon_state.call("is_missile_selected"))


func _try_fire() -> bool:
	if not _player.call("consume_missile"):
		return false
	var missile: Node2D = MissileScript.new()
	add_child(missile)
	var config := GameConfig.get_missile(_missile_id)
	missile.apply_config(config)
	var visual: Dictionary = config.get("visual", {})
	var lock_quality: Dictionary = config.get("lock_quality", {})
	missile.setup(
		_player,
		_tracker,
		_enemy,
		_particle_field,
		float(visual.get("trail_rate", trail_rate)),
		float(lock_quality.get("capability", missile_lock_capability)),
		_chaff_field
	)
	missile.connect("finished", Callable(self, "_on_missile_finished").bind(missile))
	_missiles.append(missile)
	_cooldown = GameConfig.MISSILE_LAUNCH_COOLDOWN_SECONDS
	missile_fired.emit(missile)
	return true


func _on_missile_finished(_hit_target: bool, missile: Node2D) -> void:
	var index := _missiles.find(missile)
	if index >= 0:
		_missiles.remove_at(index)
	if is_instance_valid(missile):
		missile.queue_free()


func get_alive_missiles() -> Array[Node2D]:
	return _missiles
