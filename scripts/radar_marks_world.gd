extends Node2D

## World-space display for the new player radar (RADAR TEST and formal
## Classic/Quickstart single-player).
##
## Levels 1..3 live on a fixed-radius invisible arc around the aircraft, at the
## target's current bearing relative to the nose: hollow circle / filled circle
## / inward-pointing hollow triangle. Level 4 keeps the existing white bearing
## line. A cursor sitting on the fourth target draws both the arc triangle and
## the line, so the triangle is visibly threaded by the line. GHOSTs use their
## last effective level and fade with the radar snapshot alpha.

const REFERENCE_CAMERA_ZOOM := 3.306666667

@export var player_path: NodePath
@export var radar_system_path: NodePath
@export var arc_radius_world: float = 160.0 / REFERENCE_CAMERA_ZOOM
@export var lock_line_length_world: float = 180.0 / REFERENCE_CAMERA_ZOOM
@export var lock_line_width_world: float = 4.0 / REFERENCE_CAMERA_ZOOM
@export var circle_radius_world: float = 6.0 / REFERENCE_CAMERA_ZOOM
@export var circle_line_width_world: float = 2.0 / REFERENCE_CAMERA_ZOOM
@export var triangle_radius_world: float = 12.0 / REFERENCE_CAMERA_ZOOM
@export var triangle_line_width_world: float = 2.5 / REFERENCE_CAMERA_ZOOM

var _player: Node2D
var _radar_system: Node


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node2D
	_radar_system = get_node_or_null(radar_system_path)
	if _player == null or _radar_system == null:
		push_warning("RadarMarksWorld: missing player or radar system")
	queue_redraw()


func _process(_delta: float) -> void:
	if _player != null and _radar_system != null:
		queue_redraw()


func _draw() -> void:
	if _player == null or _radar_system == null or not is_instance_valid(_player) or not bool(_player.get("alive")):
		return
	var center: Vector2 = _player.global_position
	var forward := Vector2.UP.rotated(_player.global_rotation)
	var snapshots: Array = _radar_system.call("get_snapshots")

	# Markers are drawn low level -> high level; overlapping symbols intentionally
	# draw over one another without avoidance.
	for marker_level in [1, 2, 3]:
		for snapshot in snapshots:
			var alpha := clampf(float(snapshot.get("alpha", 1.0)), 0.0, 1.0)
			if alpha <= 0.0001:
				continue
			var is_cursor := bool(snapshot.get("is_cursor", false))
			var level := int(snapshot.get("level", 1))
			var drawn_level := 3 if is_cursor else level
			if drawn_level != marker_level:
				continue
			var relative := marker_radial(snapshot)
			var radial := forward.rotated(relative)
			var location := center + radial * arc_radius_world
			var color := Color(1.0, 1.0, 1.0, alpha)
			if drawn_level == 1:
				draw_arc(location, circle_radius_world, 0.0, TAU, 32, color, circle_line_width_world, false)
			elif drawn_level == 2:
				draw_circle(location, circle_radius_world, color)
			else:
				_draw_inward_triangle(location, radial, color)

	# Level-4 bearing lines are drawn after the arc symbols, matching the
	# original layer order and letting the white line pass through its triangle.
	for snapshot in snapshots:
		if int(snapshot.get("level", 1)) != 4:
			continue
		var alpha := clampf(float(snapshot.get("alpha", 1.0)), 0.0, 1.0)
		if alpha <= 0.0001:
			continue
		var target_position: Vector2 = snapshot["position"]
		var direction: Vector2 = target_position - center
		if direction.is_zero_approx():
			direction = forward
		direction = direction.normalized()
		draw_line(
			center,
			center + direction * lock_line_length_world,
			Color(1.0, 1.0, 1.0, alpha),
			lock_line_width_world,
			false
		)


## Bearing used to place a level-1..3 (or cursor) arc symbol around the player.
## Always the remembered actual bearing relative to the nose; the radar's
## coverage half-angle is NOT applied here. Active in-cone targets already lie
## inside that cone, while targets in the 1 s exit tolerance or GHOSTs must
## keep pointing at the target's last known bearing instead of sticking to the
## end of the dashed range boundary.
func marker_radial(snapshot: Dictionary) -> float:
	return wrapf(float(snapshot.get("bearing_rad", 0.0)), -PI, PI)


func _draw_inward_triangle(location: Vector2, radial: Vector2, color: Color) -> void:
	# Larger hollow equilateral triangle: the apex points toward the aircraft,
	# and the white level-4 bearing line still passes through its empty centre.
	var points := triangle_outline_points(location, radial)
	draw_polyline(points, color, triangle_line_width_world, false)


## Closed outline of the level-3/cursor triangle: apex toward the aircraft,
## equilateral with circumradius `triangle_radius_world`, base away from it.
func triangle_outline_points(location: Vector2, radial: Vector2) -> PackedVector2Array:
	var inward := -radial
	var tangent := inward.orthogonal()
	var apex := location + inward * triangle_radius_world
	var base_center := location - inward * (triangle_radius_world * 0.5)
	var half_base := triangle_radius_world * sqrt(3.0) * 0.5
	return PackedVector2Array([
		apex,
		base_center + tangent * half_base,
		base_center - tangent * half_base,
		apex,
	])
