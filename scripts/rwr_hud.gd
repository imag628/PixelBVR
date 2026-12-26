extends Control

## Screen-space RWR / missile warning HUD.
## Enemy airborne radar: a breathing, flat white-dot annular sector around the
## own aircraft's screen position, actual screen/world bearing (not nose-relative),
## only while the enemy radar holds a lock AND the enemy bearing is inside the
## own aircraft's configured warning-response half-angle around the nose
## (current aircraft JSON default: 90 degrees; supports 0..180; no distance gate).
## Incoming missile warning: a constant dark-red wedge made of equally spaced
## short segments perpendicular to the warning's radial diameter. It overlaps
## the white annulus; the white dots are drawn after it (white above red).
## Actual screen bearing, no blind zone. Only missiles whose own active radar
## currently holds the player.

## Emitted once each time the white RWR annulus reaches its brightest point
## (breath_time = 0.5*period, then every period while the warning is active).
signal lock_tone_peak()

@export var player_path: NodePath
@export var enemy_path: NodePath
@export var missile_manager_path: NodePath
@export var reference_radius_px: float = 200.0
@export var sector_thickness_px: float = 20.0
@export var sector_half_angle_deg: float = 20.0
@export var dot_size_px: float = 1.0
@export var dot_spacing_px: float = 4.0
@export var breath_period_s: float = 1.0
@export_range(0.0, 1.0, 0.01) var min_brightness: float = 0.25
@export_range(0.0, 1.0, 0.01) var max_brightness: float = 1.0

## Incoming active-radar missile warning overlaps the white RWR annulus.
## Its inner edge (200px) sits at the middle of the white band (190..210px).
## The wedge apex angle stays 2.5 degrees: each cross segment at radial
## distance r spans the rays bearing +/- 1.25 degrees and is therefore
## perpendicular to the radial diameter. Segments are 2px thick, centres
## 5px apart, beginning at radius 201px (inner edge 200px).
const MISSILE_WARNING_HALF_ANGLE_DEG := 1.25
@export var missile_warning_inner_radius_px: float = 200.0
@export var missile_warning_outer_radius_px: float = 248.0
@export var missile_warning_line_width_px: float = 2.0
@export var missile_warning_line_spacing_px: float = 5.0

const HEMISPHERE_EPSILON := 0.0001

var _player: Node2D
var _enemy: Node2D
var _enemy_missiles: Node
var _dot_offsets: Array[Vector2] = []
var _warning_active: bool = false
var _breath_time: float = 0.0
var _next_peak_time: float = 0.5


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node2D
	_enemy = get_node_or_null(enemy_path) as Node2D
	_enemy_missiles = get_node_or_null(missile_manager_path)
	if _player == null or _enemy == null:
		push_warning("RwrHud: missing player or enemy node")
	_build_dots()
	queue_redraw()


func _build_dots() -> void:
	_dot_offsets.clear()
	var inner := reference_radius_px - sector_thickness_px * 0.5
	var outer := reference_radius_px + sector_thickness_px * 0.5
	var half_angle := deg_to_rad(sector_half_angle_deg)
	var radius := inner + dot_spacing_px * 0.5
	var last_radius := outer - dot_spacing_px * 0.5
	while radius <= last_radius + 0.001:
		var arc_step := dot_spacing_px / radius
		var count := int(floor(half_angle / arc_step + 0.0001))
		for k in range(-count, count + 1):
			var angle := float(k) * arc_step
			_dot_offsets.append(Vector2(cos(angle), sin(angle)) * radius)
		radius += dot_spacing_px


func _process(delta: float) -> void:
	var should_show := _should_show_warning()
	if should_show:
		if not _warning_active:
			_breath_time = 0.0
			_next_peak_time = maxf(breath_period_s, 0.001) * 0.5
		else:
			_breath_time += delta
			var period := maxf(breath_period_s, 0.001)
			while _breath_time >= _next_peak_time:
				# The white annulus is at maximum brightness here. Let the
				# short lock tone fire; it is never cut off if the warning ends.
				lock_tone_peak.emit()
				_next_peak_time += period
		_warning_active = true
	else:
		_warning_active = false
		_breath_time = 0.0
		_next_peak_time = maxf(breath_period_s, 0.001) * 0.5
	queue_redraw()


func _should_show_warning() -> bool:
	if _player == null or _enemy == null:
		return false
	if not is_instance_valid(_enemy) or not bool(_enemy.get("alive")):
		return false
	if not bool(_enemy.get("radar_locked")):
		return false
	var to_enemy := _enemy.global_position - _player.global_position
	if to_enemy.is_zero_approx():
		return false
	var forward := Vector2.UP.rotated(_player.global_rotation)
	var half_angle_deg := clampf(float(_player.get("enemy_tracking_warning_half_angle_deg")), 0.0, 180.0)
	var min_dot := cos(deg_to_rad(half_angle_deg))
	return forward.dot(to_enemy.normalized()) >= min_dot - HEMISPHERE_EPSILON


func get_breath_alpha() -> float:
	if not _warning_active:
		return 0.0
	var wave := 0.5 - 0.5 * cos(TAU * _breath_time / maxf(breath_period_s, 0.001))
	return lerpf(min_brightness, max_brightness, wave)


func _draw() -> void:
	if _player == null:
		return
	var center: Vector2 = _player.get_global_transform_with_canvas().origin
	# Red warning is the lower layer; white RWR dots are drawn afterwards so
	# they stay visible above the red segments where the two rings overlap.
	_draw_missile_warnings(center)
	if _warning_active and _enemy != null:
		var direction := _enemy.global_position - _player.global_position
		if not direction.is_zero_approx():
			var base_angle := direction.angle()
			var color := Color(1.0, 1.0, 1.0, clampf(get_breath_alpha(), 0.0, 1.0))
			for offset in _dot_offsets:
				var point := center + offset.rotated(base_angle)
				draw_rect(Rect2(Vector2(round(point.x), round(point.y)), Vector2(dot_size_px, dot_size_px)), color)


func _draw_missile_warnings(center: Vector2) -> void:
	if _enemy_missiles == null or _player == null:
		return
	var threats: Array = _enemy_missiles.call("get_active_radar_threats")
	for missile in threats:
		if not is_instance_valid(missile):
			continue
		var direction: Vector2 = missile.global_position - _player.global_position
		if direction.is_zero_approx():
			continue
		var bearing := direction.angle()
		var half_angle := deg_to_rad(MISSILE_WARNING_HALF_ANGLE_DEG)
		var left_angle: float = bearing - half_angle
		var right_angle: float = bearing + half_angle
		var left_ray := Vector2(cos(left_angle), sin(left_angle))
		var right_ray := Vector2(cos(right_angle), sin(right_angle))
		var radius: float = missile_warning_inner_radius_px + missile_warning_line_width_px * 0.5
		while radius + missile_warning_line_width_px * 0.5 <= missile_warning_outer_radius_px + 0.0001:
			# Equal-radius endpoints on the two wedge rays make this segment
			# perpendicular to the wedge's radial diameter.
			draw_line(
				center + left_ray * radius,
				center + right_ray * radius,
				GamePalette.DARK_RED,
				missile_warning_line_width_px,
				false
			)
			radius += missile_warning_line_spacing_px
