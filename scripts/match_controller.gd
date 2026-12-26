extends Control

## Per-match setup for the formal 1v1 solo mode.
## Spawns each fighter on a vertical line: player at x=10 km, AI at the
## symmetric right-side line x=90 km. Their vertical separation is at most
## 50 km. Both aircraft face the map centre at spawn. New random spawns are
## generated on every battle scene load (new match / restart).
## Runs in _enter_tree so positions are set before EnemyFighter creates its AI
## controller and before any radar/tracker/HUD node becomes ready.

## Touch Mode steering: native screen touches are routed by TouchControls
## (which also owns the floating buttons and multi-touch indices). This root
## controller keeps a desktop mouse fallback: press/drag in the battle area
## sets a target heading from the vector (mouse − battle-area centre). The
## target persists after release so the aircraft can finish turning to it.
const TOUCH_TARGET_DEADZONE_PX := 24.0

@export var randomize_spawns: bool = true
@export var player_spawn_x_km: float = 10.0
@export var ai_spawn_x_km: float = 90.0
## Keep spawns outside the 4 km boundary-danger band; 8 km matches the
## previous formal spawn margin.
@export var vertical_margin_km: float = 8.0
@export var max_vertical_separation_km: float = 50.0
## 0 = fresh random seed each match; non-zero is useful for deterministic tests.
@export var spawn_seed: int = 0

var _player: Node2D
var _battle_view: Control
var _mouse_touch_held: bool = false
var _touch_controls: Control


func _enter_tree() -> void:
	var player := get_node_or_null("BattleView/BattleViewport/World/PlayerFighter") as Node2D
	var enemy := get_node_or_null("BattleView/BattleViewport/World/EnemyFighter") as Node2D
	if player == null or enemy == null:
		return
	# Apply the per-battle aircraft selection before children become ready and
	# load their aircraft JSON (Quickstart randomizes each side; Solo uses F-35A).
	var available := GameConfig.get_aircraft_ids()
	var player_id := str(GameConfig.selected_player_aircraft_id)
	var ai_id := str(GameConfig.selected_ai_aircraft_id)
	if not available.has(player_id):
		player_id = GameConfig.DEFAULT_AIRCRAFT_ID
	if not available.has(ai_id):
		ai_id = GameConfig.DEFAULT_AIRCRAFT_ID
	player.set("aircraft_id", player_id)
	enemy.set("aircraft_id", ai_id)
	var player_cannon := get_node_or_null("BattleView/BattleViewport/World/CannonManager")
	if player_cannon != null:
		player_cannon.set("aircraft_id", player_id)
	if not randomize_spawns:
		return
	var rng := RandomNumberGenerator.new()
	if spawn_seed == 0:
		rng.randomize()
	else:
		rng.seed = spawn_seed
	var min_y_km := clampf(vertical_margin_km, 0.0, GameUnits.MAP_SIZE_KM.y * 0.5)
	var max_y_km := GameUnits.MAP_SIZE_KM.y - min_y_km
	var y_player_km := rng.randf_range(min_y_km, max_y_km)
	var delta_km := clampf(max_vertical_separation_km, 0.0, GameUnits.MAP_SIZE_KM.y)
	var low_ai := maxf(min_y_km, y_player_km - delta_km)
	var high_ai := minf(max_y_km, y_player_km + delta_km)
	var y_ai_km := rng.randf_range(low_ai, high_ai)
	var player_pos := Vector2(
		GameUnits.km_to_world_pixels(player_spawn_x_km),
		GameUnits.km_to_world_pixels(y_player_km)
	)
	var enemy_pos := Vector2(
		GameUnits.km_to_world_pixels(ai_spawn_x_km),
		GameUnits.km_to_world_pixels(y_ai_km)
	)
	player.position = player_pos
	enemy.position = enemy_pos
	player.rotation = _rotation_facing_center(player_pos)
	enemy.rotation = _rotation_facing_center(enemy_pos)


func _ready() -> void:
	GameSettings.load_settings_if_needed()
	_player = get_node_or_null("BattleView/BattleViewport/World/PlayerFighter") as Node2D
	_battle_view = get_node_or_null("BattleView") as Control
	_touch_controls = get_node_or_null("TouchControls") as Control


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		# A finger/mouse may be released while the pause menu has input; drop
		# the active gesture but keep the already-set target heading.
		_mouse_touch_held = false


func _canvas_position(screen_position: Vector2) -> Vector2:
	# Match the pause menu's conversion: event positions may be in window
	# content space while the viewport uses the 2560x1440 logical canvas.
	return get_global_transform_with_canvas().affine_inverse() * screen_position


func _can_use_touch() -> bool:
	if not GameSettings.touch_mode:
		return false
	if _player == null or _battle_view == null:
		return false
	if get_tree().paused:
		return false
	return bool(_player.get("alive"))


func _apply_touch_target(canvas_position: Vector2) -> bool:
	if _player == null or _battle_view == null:
		return false
	var rect := _battle_view.get_global_rect()
	if not rect.has_point(canvas_position):
		return false
	var center := rect.position + rect.size * 0.5
	var offset := canvas_position - center
	if offset.length() < TOUCH_TARGET_DEADZONE_PX:
		return false
	# Camera ignores rotation and looks straight down at the player at the
	# battle-area centre, so screen direction == world direction here.
	_player.call("set_touch_target_heading", offset.angle())
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			_mouse_touch_held = false
			return
		if not _can_use_touch() or _mouse_touch_held:
			return
		var mouse_canvas := _canvas_position(event.position)
		if _battle_view == null or not _battle_view.get_global_rect().has_point(mouse_canvas):
			return
		if _touch_controls != null and bool(_touch_controls.call("is_point_over_controls", mouse_canvas)):
			return
		_mouse_touch_held = true
		_apply_touch_target(mouse_canvas)
	elif event is InputEventMouseMotion and _mouse_touch_held:
		if _can_use_touch():
			var motion_canvas := _canvas_position(event.position)
			if _touch_controls != null and bool(_touch_controls.call("is_point_over_controls", motion_canvas)):
				return
			_apply_touch_target(motion_canvas)


func _rotation_facing_center(from_position: Vector2) -> float:
	var direction := (GameUnits.MAP_CENTER - from_position)
	if direction.length_squared() <= 0.000001:
		return 0.0
	direction = direction.normalized()
	# FlightController forward at rotation r is Vector2.UP.rotated(r), whose
	# world angle is r - PI/2; therefore rotation = direction.angle() + PI/2.
	return direction.angle() + PI * 0.5
