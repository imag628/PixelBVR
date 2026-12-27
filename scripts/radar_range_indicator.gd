extends Node2D

## World-space radar boundary rays attached to the player aircraft.
##
## Formerly a screen-space HUD drawing fixed 160px rays. Now drawn inside the
## battle World with fixed WORLD length/thickness; the camera transforms it like
## the aircraft itself. The rays are recomputed from the live aircraft position
## and heading every frame, so moving/zooming any camera never changes their
## offsets or size relative to the aircraft. Geometry preserves the reference
## camera look by converting old screen pixels at zoom 3.306666667 to world px.

const REFERENCE_CAMERA_ZOOM := 3.306666667

@export var player_path: NodePath
## Formerly 160 px on screen at the reference zoom.
@export var indicator_length_world: float = 160.0 / REFERENCE_CAMERA_ZOOM
@export var dash_near_world: float = 12.0 / REFERENCE_CAMERA_ZOOM
@export var dash_far_world: float = 5.0 / REFERENCE_CAMERA_ZOOM
@export var gap_near_world: float = 4.0 / REFERENCE_CAMERA_ZOOM
@export var gap_far_world: float = 14.0 / REFERENCE_CAMERA_ZOOM
@export var line_width_world: float = 2.0 / REFERENCE_CAMERA_ZOOM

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
	# World coordinates: this node lives in World with identity transform, so
	# its local drawing space is the battle world, transformed by any camera.
	var center: Vector2 = _player.global_position
	var forward := Vector2.UP.rotated(_player.global_rotation)
	var half_angle := deg_to_rad(float(_radar.get("search_half_angle_deg")))
	var white := Color(1.0, 1.0, 1.0, 1.0)

	_draw_dashed_ray(center, forward.rotated(-half_angle), white)
	_draw_dashed_ray(center, forward.rotated(half_angle), white)


func _draw_dashed_ray(origin: Vector2, direction: Vector2, color: Color) -> void:
	var cursor := 0.0
	while cursor < indicator_length_world:
		var t := clampf(cursor / indicator_length_world, 0.0, 1.0)
		var dash_length := lerpf(dash_near_world, dash_far_world, t)
		var gap_length := lerpf(gap_near_world, gap_far_world, t)
		var segment_end := minf(cursor + dash_length, indicator_length_world)
		draw_line(origin + direction * cursor, origin + direction * segment_end, color, line_width_world, false)
		cursor = segment_end + gap_length
