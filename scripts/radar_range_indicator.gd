extends Control

## Screen-space radar boundary indicator, fixed in screen pixels.
##
## This Control sits outside the battle SubViewport, so Camera2D zoom never
## changes the length or thickness of the two 2 km indicator dashes. It reads
## the live PlayerFighter position/heading and the Radar node's configured
## half-angle (1..180 degrees), then draws both boundary rays from the
## fighter's projected screen point.
## Any other constant-on-screen-size UI marker should also live in this layer.

@export var player_path: NodePath
@export_range(40.0, 600.0, 1.0) var indicator_length_px: float = 160.0
@export_range(2.0, 32.0, 0.5) var dash_near_px: float = 12.0
@export_range(2.0, 32.0, 0.5) var dash_far_px: float = 5.0
@export_range(2.0, 32.0, 0.5) var gap_near_px: float = 4.0
@export_range(2.0, 32.0, 0.5) var gap_far_px: float = 14.0
@export_range(1.0, 8.0, 0.5) var line_width_px: float = 2.0

var _player: Node2D
var _radar: Node2D


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node2D
	if _player == null:
		push_warning("RadarRangeIndicator: player node not found at %s" % str(player_path))
	else:
		_radar = _player.get_node_or_null("Radar") as Node2D
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if _player == null or _radar == null:
		return

	# Project the point mass and its nose-up forward vector into the battle
	# subviewport's pixel coordinates. This stays correct under camera zoom.
	var world_to_canvas := _player.get_global_transform_with_canvas()
	var center := world_to_canvas.origin
	var forward := (-world_to_canvas.y).normalized()
	var half_angle := deg_to_rad(float(_radar.get("search_half_angle_deg")))
	var white := Color(1.0, 1.0, 1.0, 1.0)

	_draw_dashed_ray(center, forward.rotated(-half_angle), white)
	_draw_dashed_ray(center, forward.rotated(half_angle), white)


func _draw_dashed_ray(origin: Vector2, direction: Vector2, color: Color) -> void:
	var cursor := 0.0
	while cursor < indicator_length_px:
		# Same white ink the whole way; only the dash pattern loses density
		# toward the far end (dashes shorten, gaps grow). No colour gradient.
		var t := clampf(cursor / indicator_length_px, 0.0, 1.0)
		var dash_length := lerpf(dash_near_px, dash_far_px, t)
		var gap_length := lerpf(gap_near_px, gap_far_px, t)
		var segment_end := minf(cursor + dash_length, indicator_length_px)
		draw_line(origin + direction * cursor, origin + direction * segment_end, color, line_width_px, false)
		cursor = segment_end + gap_length
