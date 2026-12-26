extends Node

## Shared screen-space HUD shake. On every rendered frame a single integer
## pixel offset (max +/-2 px) is applied to the whole minimap, the battle-area
## white border, and the whole status readout block. The world and gameplay
## are never moved. Triggers: successful missile fire pulse, sustained stall,
## and current_g staying at or above 8 G for 0.3 s. A destruction pulse uses the
## same short shared HUD offset (0.2 s) when an aircraft is destroyed. Each
## real enemy-cannon hit on the player refreshes a 0.12 s hit pulse; pulses
## share the same +/-2 px offset and never add their amplitude together.

@export var minimap_path: NodePath
@export var battle_frame_path: NodePath
@export var flight_readout_path: NodePath
@export var enemy_missile_readout_path: NodePath
@export var player_path: NodePath
@export var missile_manager_path: NodePath
@export_range(0, 8, 1) var max_offset_px: int = 2
@export var launch_pulse_seconds: float = 0.2
@export var destruction_pulse_seconds: float = 0.2
@export var hit_pulse_seconds: float = 0.12
@export var overload_threshold_g: float = 8.0
@export var overload_hold_seconds: float = 0.3

var _minimap: Control
var _battle_frame: Control
var _flight_readout: Control
var _enemy_missile_readout: Control
var _player: Node
var _missile_manager: Node
var _launch_remaining: float = 0.0
var _destruction_remaining: float = 0.0
var _hit_remaining: float = 0.0
var _overload_hold: float = 0.0
var _applied_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	_minimap = get_node_or_null(minimap_path) as Control
	_battle_frame = get_node_or_null(battle_frame_path) as Control
	_flight_readout = get_node_or_null(flight_readout_path) as Control
	_enemy_missile_readout = get_node_or_null(enemy_missile_readout_path) as Control
	_player = get_node_or_null(player_path)
	_missile_manager = get_node_or_null(missile_manager_path)
	if _missile_manager != null and _missile_manager.has_signal("missile_fired"):
		_missile_manager.connect("missile_fired", Callable(self, "_on_missile_fired"))
	else:
		push_warning("UiShake: missile manager / missile_fired signal not found")


func _exit_tree() -> void:
	# Leave the HUD at its layout position if this controller is removed.
	_apply_offset(Vector2.ZERO)


func _on_missile_fired(_missile: Node2D) -> void:
	_launch_remaining = launch_pulse_seconds


func trigger_destruction() -> void:
	_destruction_remaining = destruction_pulse_seconds


func trigger_hit() -> void:
	_hit_remaining = hit_pulse_seconds


func reset_offset() -> void:
	## Pause uses this so the HUD enters the menu at its layout position.
	_apply_offset(Vector2.ZERO)


func _process(delta: float) -> void:
	if _launch_remaining > 0.0:
		_launch_remaining = maxf(0.0, _launch_remaining - delta)
	if _destruction_remaining > 0.0:
		_destruction_remaining = maxf(0.0, _destruction_remaining - delta)
	if _hit_remaining > 0.0:
		_hit_remaining = maxf(0.0, _hit_remaining - delta)

	var stalled := false
	if _player != null:
		stalled = bool(_player.get("alive")) and bool(_player.get("deep_stalled"))
		var current_g := float(_player.get("current_g"))
		if current_g >= overload_threshold_g:
			_overload_hold += delta
		else:
			_overload_hold = 0.0

	var overloaded := _overload_hold >= overload_hold_seconds
	var shaking := _launch_remaining > 0.0 or _destruction_remaining > 0.0 or _hit_remaining > 0.0 or stalled or overloaded
	var desired_offset := Vector2.ZERO
	if shaking and max_offset_px > 0:
		desired_offset = Vector2(
			randi_range(-max_offset_px, max_offset_px),
			randi_range(-max_offset_px, max_offset_px)
		)
	_apply_offset(desired_offset)


func _apply_offset(desired_offset: Vector2) -> void:
	var delta_offset := desired_offset - _applied_offset
	if delta_offset == Vector2.ZERO:
		return
	for target in [_minimap, _battle_frame, _flight_readout, _enemy_missile_readout]:
		if target != null and is_instance_valid(target):
			target.position += delta_offset
	_applied_offset = desired_offset
