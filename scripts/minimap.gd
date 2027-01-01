extends Control

## Top-left minimap: the square represents the full 100 x 100 km battle map.
## It shows a hollow white player triangle (apex slightly under 60 degrees),
## the configured radar search wedge (default 40 km / 120 degrees) as a white outline, the
## locked/ghost enemy as a "+", and friendly in-flight missiles as upright "*".
## It stays intentionally simple: just the white square frame and white marks;
## no boundary-zone or boundary colour is drawn on the minimap.
## Reads the live PlayerFighter and Radar nodes every frame, so it follows any
## future movement or heading changes automatically.

@export_range(1, 16, 1, "or_greater") var border_width_px: int = 2
@export_range(8.0, 64.0, 0.5) var triangle_height_px: float = 20.0
@export_range(30.0, 70.0, 0.5) var triangle_apex_deg: float = 54.0
@export_range(1.0, 8.0, 0.5) var triangle_line_width_px: float = 2.0
@export_range(1.0, 8.0, 0.5) var radar_line_width_px: float = 2.0
@export var player_path: NodePath
@export var tracker_path: NodePath
@export var missile_manager_path: NodePath

var _player: Node2D
var _radar: Node2D
var _tracker: Node
var _missile_manager: Node
## 5v5: friendly aircraft come directly from the team roster (not radar) and
## are drawn as small hollow diamonds. All blue missile managers feed stars.
var _friendly_units: Array = []
var _friendly_missile_managers: Array = []
var _marker_scale: float = 1.0
## Radar test mode uses the new multi-target radar instead of the legacy
## single-target tracker marker. Null in every formal mode (old behavior kept).
var _graded_radar: Node

## 5x5 white asterisk for friendly missiles, always screen-upright.
const FRIENDLY_MISSILE_STAR := [
	"..#..",
	"#.#.#",
	".###.",
	"#.#.#",
	"..#..",
]


func _ready() -> void:
	size = Vector2(560.0, 560.0)
	border_width_px *= 2
	_marker_scale = 1.25
	triangle_height_px *= _marker_scale
	triangle_line_width_px *= _marker_scale
	radar_line_width_px *= _marker_scale
	_player = get_node_or_null(player_path) as Node2D
	if _player == null:
		push_warning("Minimap: player node not found at %s" % str(player_path))
	else:
		_radar = _player.get_node_or_null("Radar") as Node2D
	_tracker = get_node_or_null(tracker_path)
	_missile_manager = get_node_or_null(missile_manager_path)
	queue_redraw()


func _process(_delta: float) -> void:
	# PlayerFighter is the single source of truth for position and heading.
	queue_redraw()


func set_graded_radar(radar_system: Node) -> void:
	_graded_radar = radar_system
	queue_redraw()


func set_friendly_units(units: Array) -> void:
	_friendly_units = units.duplicate()
	queue_redraw()


func set_friendly_missile_managers(managers: Array) -> void:
	_friendly_missile_managers = managers.duplicate()
	queue_redraw()


func _draw() -> void:
	var white := GamePalette.WHITE
	draw_rect(Rect2(Vector2.ZERO, size), GamePalette.BLACK)

	var border := float(border_width_px)
	var inner := Rect2(border, border, maxf(size.x - border * 2.0, 0.0), maxf(size.y - border * 2.0, 0.0))

	if _player != null:
		if _radar != null:
			_draw_radar_wedge(inner, white)
		if _graded_radar != null:
			_draw_graded_targets(inner)
		elif _tracker != null:
			_draw_enemy_marker(inner, white)
		if not _friendly_units.is_empty():
			_draw_friendly_units(inner, white)
		if _missile_manager != null:
			_draw_friendly_missiles(inner)
		if bool(_player.get("alive")):
			_draw_player_triangle(inner, white)

	# Border is drawn last so it stays clean above anything clipped at the edge.
	draw_rect(Rect2(0.0, 0.0, size.x, border), white)
	draw_rect(Rect2(0.0, size.y - border, size.x, border), white)
	draw_rect(Rect2(0.0, border, border, maxf(size.y - border * 2.0, 0.0)), white)
	draw_rect(Rect2(size.x - border, border, border, maxf(size.y - border * 2.0, 0.0)), white)


func _draw_graded_targets(inner: Rect2) -> void:
	if _graded_radar == null:
		return
	var snapshots: Array = _graded_radar.call("get_snapshots")
	# Low levels first, matching the HUD's stacking intent; coincident targets
	# are intentionally allowed to draw over one another.
	for level_wanted in [1, 2, 3, 4]:
		for snapshot in snapshots:
			if int(snapshot.get("level", 1)) != level_wanted:
				continue
			var alpha := clampf(float(snapshot.get("alpha", 1.0)), 0.0, 1.0)
			if alpha <= 0.0001:
				continue
			var color := Color(1.0, 1.0, 1.0, alpha)
			var world_position: Vector2 = snapshot["position"]
			var center := _world_to_minimap(world_position, inner)
			match level_wanted:
				1:
					_draw_graded_hollow_circle(center, color)
				2, 3:
					_draw_graded_filled_circle(center, color)
				4:
					_draw_graded_cross(center, color)
			if bool(snapshot.get("is_cursor", false)):
				_draw_graded_cursor_bars(center, color)


func _draw_graded_hollow_circle(center: Vector2, color: Color) -> void:
	# Centre-line radius 4.5 * marker_scale with the existing cross line width.
	# Outer radius is therefore 5.5 * marker_scale, slightly under the cross 7.5.
	draw_arc(center, 4.5 * _marker_scale, 0.0, TAU, 32, color, 2.0 * _marker_scale, false)


func _draw_graded_filled_circle(center: Vector2, color: Color) -> void:
	draw_circle(center, 5.5 * _marker_scale, color)


func _draw_graded_cross(center: Vector2, color: Color) -> void:
	var half := 6.0 * _marker_scale
	draw_line(center - Vector2(half, 0.0), center + Vector2(half, 0.0), color, 2.0 * _marker_scale, false)
	draw_line(center - Vector2(0.0, half), center + Vector2(0.0, half), color, 2.0 * _marker_scale, false)


func _draw_graded_cursor_bars(center: Vector2, color: Color) -> void:
	# Fixed positions shared by circle and cross: +-9 * marker_scale centres.
	var half_length := 6.0 * _marker_scale
	var width := 2.0 * _marker_scale
	for offset_y in [-9.0 * _marker_scale, 9.0 * _marker_scale]:
		draw_line(
			center + Vector2(-half_length, offset_y),
			center + Vector2(half_length, offset_y),
			color,
			width,
			false
		)


func _draw_enemy_marker(inner: Rect2, white: Color) -> void:
	var snapshot: Dictionary = _tracker.call("get_display_snapshot")
	if not bool(snapshot.get("visible", false)):
		return
	var state := int(snapshot["state"])
	var color := white
	if state == 2:
		var alpha := float(snapshot["ghost_alpha"])
		if alpha <= 0.0:
			return
		color = Color(1.0, 1.0, 1.0, alpha)
	var center := _world_to_minimap(snapshot["position"], inner)
	var half := 6.0 * _marker_scale
	draw_line(center - Vector2(half, 0.0), center + Vector2(half, 0.0), color, 2.0 * _marker_scale, false)
	draw_line(center - Vector2(0.0, half), center + Vector2(0.0, half), color, 2.0 * _marker_scale, false)


func _draw_friendly_missiles(inner: Rect2) -> void:
	var managers: Array = []
	if not _friendly_missile_managers.is_empty():
		managers = _friendly_missile_managers
	elif _missile_manager != null:
		managers = [_missile_manager]
	var seen: Dictionary = {}
	for manager in managers:
		if manager == null or not is_instance_valid(manager) or not manager.has_method("get_alive_missiles"):
			continue
		var missiles: Array = manager.call("get_alive_missiles")
		for missile in missiles:
			if not is_instance_valid(missile):
				continue
			var id := int(missile.get_instance_id())
			if seen.has(id):
				continue
			seen[id] = true
			_draw_missile_star(_world_to_minimap(missile.global_position, inner), GamePalette.WHITE)


func _draw_friendly_units(inner: Rect2, white: Color) -> void:
	var radius := 8.0 * _marker_scale
	for raw_unit in _friendly_units:
		var unit := raw_unit as Node2D
		if unit == null or not is_instance_valid(unit) or unit == _player or not bool(unit.get("alive")):
			continue
		var center := _world_to_minimap(unit.global_position, inner)
		var points := PackedVector2Array([
			center + Vector2(0.0, -radius),
			center + Vector2(radius, 0.0),
			center + Vector2(0.0, radius),
			center + Vector2(-radius, 0.0),
			center + Vector2(0.0, -radius),
		])
		draw_polyline(points, white, 2.0 * _marker_scale, false)


func _draw_missile_star(center: Vector2, color: Color) -> void:
	var origin := (center - Vector2(2.0, 2.0) * _marker_scale).round()
	for row in range(FRIENDLY_MISSILE_STAR.size()):
		var bits: String = FRIENDLY_MISSILE_STAR[row]
		for col in range(bits.length()):
			if bits[col] == "#":
				draw_rect(Rect2(origin + Vector2(col, row) * _marker_scale, Vector2.ONE * _marker_scale), color)


func _draw_radar_wedge(inner: Rect2, white: Color) -> void:
	var search_range_km := float(_radar.get("search_range_km"))
	var half_angle := deg_to_rad(float(_radar.get("search_half_angle_deg")))
	var radius := search_range_km / GameUnits.MAP_SIZE_KM.x * inner.size.x
	if radius <= 0.0:
		return

	var center := _world_to_minimap(_radar.global_position, inner)
	var forward_angle := -PI * 0.5 + _radar.global_rotation
	var left_angle := forward_angle - half_angle
	var right_angle := forward_angle + half_angle

	draw_line(center, center + Vector2(cos(left_angle), sin(left_angle)) * radius, white, radar_line_width_px, false)
	draw_line(center, center + Vector2(cos(right_angle), sin(right_angle)) * radius, white, radar_line_width_px, false)
	# Draw the sweep explicitly from left to right so half-angles above 90°
	# (including the full 360° case at 180°) render the intended major arc.
	var arc_points := PackedVector2Array()
	var arc_steps := maxi(48, int(ceil(absf(right_angle - left_angle) / TAU * 96.0)))
	for i in range(arc_steps + 1):
		var angle := lerpf(left_angle, right_angle, float(i) / float(arc_steps))
		arc_points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	draw_polyline(arc_points, white, radar_line_width_px, false)


func _draw_player_triangle(inner: Rect2, white: Color) -> void:
	var center := _world_to_minimap(_player.global_position, inner)
	var forward := Vector2.UP.rotated(_player.global_rotation)
	var right := Vector2.RIGHT.rotated(_player.global_rotation)
	var height := triangle_height_px
	var half_base := height * tan(deg_to_rad(triangle_apex_deg * 0.5))

	# Centroid at the player's mapped position; nose points along heading.
	var apex := center + forward * (height * 2.0 / 3.0)
	var base_center := center - forward * (height / 3.0)
	var base_left := base_center - right * half_base
	var base_right := base_center + right * half_base

	# Hollow outline only.
	draw_line(apex, base_left, white, triangle_line_width_px, false)
	draw_line(base_left, base_right, white, triangle_line_width_px, false)
	draw_line(base_right, apex, white, triangle_line_width_px, false)


func _world_to_minimap(world_point: Vector2, inner: Rect2) -> Vector2:
	return Vector2(
		inner.position.x + world_point.x / GameUnits.MAP_SIZE.x * inner.size.x,
		inner.position.y + world_point.y / GameUnits.MAP_SIZE.y * inner.size.y
	)
