extends Node

## Central battle feedback for aircraft destruction. Enemy destruction triggers
## the pixel explosion, the short HUD shake pulse and the Target Destroyed
## notice. play_aircraft_destruction() is the reusable player/future aircraft
## entry point for explosion + shake (the enemy-only notice is separate).

@export var enemy_path: NodePath
@export var player_path: NodePath
@export var destruction_field_path: NodePath
@export var ui_shake_path: NodePath
@export var destroyed_notice_path: NodePath

var _destruction_field: Node
var _ui_shake: Node
var _destroyed_notice: Control


func _ready() -> void:
	_destruction_field = get_node_or_null(destruction_field_path)
	_ui_shake = get_node_or_null(ui_shake_path)
	_destroyed_notice = get_node_or_null(destroyed_notice_path) as Control
	var enemy := get_node_or_null(enemy_path)
	if enemy != null and enemy.has_signal("destroyed"):
		enemy.connect("destroyed", Callable(self, "_on_enemy_destroyed"))
	else:
		push_warning("BattleFeedback: enemy / destroyed signal not found")
	var player := get_node_or_null(player_path)
	if player != null and player.has_signal("destroyed"):
		player.connect("destroyed", Callable(self, "_on_player_destroyed"))
	else:
		push_warning("BattleFeedback: player / destroyed signal not found")
	if player != null and player.has_signal("cannon_hit_taken"):
		player.connect("cannon_hit_taken", Callable(self, "_on_player_cannon_hit"))


func _on_enemy_destroyed(world_position: Vector2) -> void:
	play_aircraft_destruction(world_position)
	if _destroyed_notice != null and is_instance_valid(_destroyed_notice):
		_destroyed_notice.call("show_notice")


## Player death reuses the explosion and shake only; no enemy-only notice.
func _on_player_destroyed(world_position: Vector2) -> void:
	play_aircraft_destruction(world_position)


## Each real enemy-cannon hit refreshes a short shared HUD shake pulse.
func _on_player_cannon_hit(_hit_position: Vector2) -> void:
	if _ui_shake != null and is_instance_valid(_ui_shake):
		_ui_shake.call("trigger_hit")


## Reusable explosion + shake entry point for a destroyed aircraft. Future
## player destruction can call this without showing the enemy-only notice.
func play_aircraft_destruction(world_position: Vector2) -> void:
	if _destruction_field != null and is_instance_valid(_destruction_field):
		_destruction_field.call("spawn_explosion", world_position)
	if _ui_shake != null and is_instance_valid(_ui_shake):
		_ui_shake.call("trigger_destruction")
