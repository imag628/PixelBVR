extends Node2D

## World-space fixed-forward cannon bore sight around the player aircraft.
## Visible only while the cannon is selected. The white dashed ray starts just
## beyond the white RWR annulus and extends outwards along the aircraft nose.
## Once screen-space fixed pixels, all lengths/thicknesses are now fixed WORLD
## lengths converted at reference camera zoom 3.306666667; any camera therefore
## moves/zooms them together with the aircraft.
##
## The ray doubles as the cannon heat / reload gauge:
##   * reloading: visible prefix [0, L*p], p = 1 - reload_remaining/reload_seconds
##   * otherwise: visible outer suffix [L*h, L], h = heat / heat_capacity
## Reload overrides heat. Dash geometry is fixed; only intersections with the
## current window are drawn (no alpha fade, no colour change, no reshuffling).

const REFERENCE_CAMERA_ZOOM := 3.306666667

@export var player_path: NodePath
@export var weapon_state_path: NodePath
@export var cannon_manager_path: NodePath
## Formerly 218px from the aircraft on screen at the reference zoom.
@export var start_radius_world: float = 218.0 / REFERENCE_CAMERA_ZOOM
## Formerly 80px on screen at the reference zoom.
@export var indicator_length_world: float = 80.0 / REFERENCE_CAMERA_ZOOM
@export var dash_near_world: float = 12.0 / REFERENCE_CAMERA_ZOOM
@export var dash_far_world: float = 5.0 / REFERENCE_CAMERA_ZOOM
@export var gap_near_world: float = 4.0 / REFERENCE_CAMERA_ZOOM
@export var gap_far_world: float = 14.0 / REFERENCE_CAMERA_ZOOM
@export var line_width_world: float = 2.0 / REFERENCE_CAMERA_ZOOM

var _player: Node2D
var _weapon_state: Node
var _cannon_manager: Node


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node2D
	_weapon_state = get_node_or_null(weapon_state_path)
	_cannon_manager = get_node_or_null(cannon_manager_path)
	if _player == null or _weapon_state == null or _cannon_manager == null:
		push_warning("CannonReticleHud: player, weapon state or cannon manager not found")
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


func _is_cannon_selected() -> bool:
	return _weapon_state != null and is_instance_valid(_weapon_state) and bool(_weapon_state.call("is_cannon_selected"))


## Returns the currently visible part of the ray as (u_min, u_max) in WORLD
## pixels from its inner end (u=0 at start_radius_world). Hidden for any reason
## returns Vector2.ZERO; overheat returns (L, L).
func get_visible_range() -> Vector2:
	if _player == null or _cannon_manager == null or not _is_cannon_selected():
		return Vector2.ZERO
	if not bool(_player.get("alive")):
		return Vector2.ZERO
	var reload_left := float(_cannon_manager.get("reload_remaining"))
	if reload_left > 0.0:
		var reload_total := maxf(float(_cannon_manager.get("reload_seconds")), 0.001)
		var progress := clampf(1.0 - reload_left / reload_total, 0.0, 1.0)
		return Vector2(0.0, indicator_length_world * progress)
	var capacity := maxf(float(_cannon_manager.get("heat_capacity")), 0.001)
	var heat_ratio := clampf(float(_cannon_manager.get("heat")) / capacity, 0.0, 1.0)
	return Vector2(indicator_length_world * heat_ratio, indicator_length_world)


func _draw() -> void:
	var visible_range := get_visible_range()
	if visible_range.y <= visible_range.x + 0.0001:
		return
	# World coordinates inside the battle World.
	var origin: Vector2 = _player.global_position
	var forward := Vector2.UP.rotated(_player.global_rotation)
	_draw_dashed_ray(origin, forward, Color(1.0, 1.0, 1.0, 1.0), visible_range.x, visible_range.y)


func _draw_dashed_ray(origin: Vector2, direction: Vector2, color: Color, u_min: float, u_max: float) -> void:
	var cursor := 0.0
	while cursor < indicator_length_world and cursor < u_max:
		var t := clampf(cursor / indicator_length_world, 0.0, 1.0)
		var dash_length := lerpf(dash_near_world, dash_far_world, t)
		var gap_length := lerpf(gap_near_world, gap_far_world, t)
		var segment_end := minf(cursor + dash_length, indicator_length_world)
		var visible_start := maxf(cursor, u_min)
		var visible_end := minf(segment_end, u_max)
		if visible_end > visible_start:
			draw_line(
				origin + direction * (start_radius_world + visible_start),
				origin + direction * (start_radius_world + visible_end),
				color,
				line_width_world,
				false
			)
		cursor = segment_end + gap_length
