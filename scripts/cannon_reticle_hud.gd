extends Control

## Screen-space fixed-forward cannon bore sight. Visible only while the cannon
## is selected. A white dashed ray starts just beyond the white RWR annulus
## (190..210px; start 218px with an 8px gap) and extends 80px outwards along
## the aircraft nose (half of the 160px radar range indicator).
##
## The ray doubles as the cannon heat / reload gauge (design section 19):
##   * reloading: visible prefix [0, 80*p], p = 1 - reload_remaining/reload_seconds
##     (starts completely hidden; grows from the inner end outward, full at finish)
##   * otherwise: visible outer suffix [80*h, 80], h = heat / heat_capacity
##     (heating erases from the inner end outward; cooling reveals outer -> inner)
## Reload overrides heat. Dash geometry is fixed; only intersections with the
## current window are drawn (no alpha fade, no colour change, no reshuffling).

@export var player_path: NodePath
@export var weapon_state_path: NodePath
@export var cannon_manager_path: NodePath
@export_range(180.0, 320.0, 1.0) var start_radius_px: float = 218.0
@export_range(20.0, 200.0, 1.0) var indicator_length_px: float = 80.0
@export_range(2.0, 24.0, 0.5) var dash_near_px: float = 12.0
@export_range(2.0, 24.0, 0.5) var dash_far_px: float = 5.0
@export_range(1.0, 24.0, 0.5) var gap_near_px: float = 4.0
@export_range(1.0, 24.0, 0.5) var gap_far_px: float = 14.0
@export_range(1.0, 6.0, 0.5) var line_width_px: float = 2.0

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


## Returns the currently visible part of the 80px ray as (u_min, u_max) in
## pixels from its inner end (u=0 at 218px from aircraft, u=80 at 298px).
## Hidden for any reason returns Vector2.ZERO; overheat returns (80, 80).
func get_visible_range() -> Vector2:
	if _player == null or _cannon_manager == null or not _is_cannon_selected():
		return Vector2.ZERO
	if not bool(_player.get("alive")):
		return Vector2.ZERO
	var reload_left := float(_cannon_manager.get("reload_remaining"))
	if reload_left > 0.0:
		var reload_total := maxf(float(_cannon_manager.get("reload_seconds")), 0.001)
		var progress := clampf(1.0 - reload_left / reload_total, 0.0, 1.0)
		return Vector2(0.0, indicator_length_px * progress)
	var capacity := maxf(float(_cannon_manager.get("heat_capacity")), 0.001)
	var heat_ratio := clampf(float(_cannon_manager.get("heat")) / capacity, 0.0, 1.0)
	return Vector2(indicator_length_px * heat_ratio, indicator_length_px)


func _draw() -> void:
	var visible_range := get_visible_range()
	if visible_range.y <= visible_range.x + 0.0001:
		return
	var world_to_canvas := _player.get_global_transform_with_canvas()
	var center := world_to_canvas.origin
	var forward := (-world_to_canvas.y).normalized()
	_draw_dashed_ray(center, forward, Color(1.0, 1.0, 1.0, 1.0), visible_range.x, visible_range.y)


func _draw_dashed_ray(origin: Vector2, direction: Vector2, color: Color, u_min: float, u_max: float) -> void:
	var cursor := 0.0
	while cursor < indicator_length_px and cursor < u_max:
		# Same near-dense / far-sparse white ink as the radar range indicator,
		# over a total ray length of half of its 160px (80px), starting at 218px.
		var t := clampf(cursor / indicator_length_px, 0.0, 1.0)
		var dash_length := lerpf(dash_near_px, dash_far_px, t)
		var gap_length := lerpf(gap_near_px, gap_far_px, t)
		var segment_end := minf(cursor + dash_length, indicator_length_px)
		var visible_start := maxf(cursor, u_min)
		var visible_end := minf(segment_end, u_max)
		if visible_end > visible_start:
			draw_line(
				origin + direction * (start_radius_px + visible_start),
				origin + direction * (start_radius_px + visible_end),
				color,
				line_width_px,
				false
			)
		cursor = segment_end + gap_length
