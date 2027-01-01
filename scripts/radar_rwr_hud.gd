extends Node2D

## Multi-source RWR for the new radar test (RADAR TEST only).
##
## Each enemy radar that currently has the player as an active (non-GHOST)
## target contributes its own white warning ring. The ring is centred on the
## player and points at that enemy radar's world position. Rings are drawn
## independently and may overlap. Every ring breathes (25%..100%, 1 s) except
## a source that has locked the player as level 4: that ring stays at full
## brightness. New RWR white-ring half-angle is 10 degrees (old RwrHud: 20).
##
## Red incoming active-radar missile warnings retain the old geometry, draw
## order and full-strength behaviour; white rings are drawn after red.
## The old lock-tone pulse is restored: whenever at least one white ring is
## present, emit `lock_tone_peak` at the legacy breathing-peak cadence
## (first at 0.5s, then once per period). A steady-only (all level 4) ring set
## still keeps pulsing; all rings gone resets the timer. BattleAudio plays the
## same radar_lock_warning.wav through the same two-voice pool as the old RwrHud.

const REFERENCE_CAMERA_ZOOM := 3.306666667
signal lock_tone_peak

@export var player_path: NodePath
@export var missile_manager_path: NodePath
## Formerly 200 reference screen px, matching old RwrHud geometry.
@export var reference_radius_world: float = 200.0 / REFERENCE_CAMERA_ZOOM
@export var sector_thickness_world: float = 20.0 / REFERENCE_CAMERA_ZOOM
@export var sector_half_angle_deg: float = 10.0
@export var dot_size_world: float = 1.0 / REFERENCE_CAMERA_ZOOM
@export var dot_spacing_world: float = 4.0 / REFERENCE_CAMERA_ZOOM
@export var breath_period_s: float = 1.0
@export_range(0.0, 1.0, 0.01) var min_brightness: float = 0.25
@export_range(0.0, 1.0, 0.01) var max_brightness: float = 1.0

## Red incoming active-radar missile warning geometry (unchanged from RwrHud).
const MISSILE_WARNING_HALF_ANGLE_DEG := 1.25
@export var missile_warning_inner_radius_world: float = 200.0 / REFERENCE_CAMERA_ZOOM
@export var missile_warning_outer_radius_world: float = 248.0 / REFERENCE_CAMERA_ZOOM
@export var missile_warning_line_width_world: float = 2.0 / REFERENCE_CAMERA_ZOOM
@export var missile_warning_line_spacing_world: float = 5.0 / REFERENCE_CAMERA_ZOOM

var _player: Node2D
var _enemy_missiles: Node
var _enemy_missile_managers: Array = []
var _sources: Array = []
var _dot_offsets: Array[Vector2] = []
var _breath_time: float = 0.0
var _breathing_active: bool = false
var _warning_active: bool = false
var _warning_time: float = 0.0
var _next_tone_time: float = 0.0


func _ready() -> void:
	if AndroidLayout.is_android_layout():
		# Same Android-only 2x warning geometry as legacy RwrHud.
		reference_radius_world *= 2.0
		sector_thickness_world *= 2.0
		dot_size_world *= 2.0
		dot_spacing_world *= 2.0
		missile_warning_inner_radius_world *= 2.0
		missile_warning_outer_radius_world *= 2.0
		missile_warning_line_width_world *= 2.0
		missile_warning_line_spacing_world *= 2.0
	_player = get_node_or_null(player_path) as Node2D
	_enemy_missiles = get_node_or_null(missile_manager_path)
	if _player == null:
		push_warning("RadarRwrHud: missing player node")
	_build_dots()
	queue_redraw()


func set_sources(sources: Array) -> void:
	_sources = sources.duplicate()
	_breath_time = 0.0
	_breathing_active = false
	_warning_active = false
	_warning_time = 0.0
	_next_tone_time = 0.0
	queue_redraw()


## 5v5: the human's RWR must watch every hostile launcher, not one pair.
func set_missile_managers(managers: Array) -> void:
	_enemy_missile_managers = managers.duplicate()
	queue_redraw()


func _build_dots() -> void:
	_dot_offsets.clear()
	var inner := reference_radius_world - sector_thickness_world * 0.5
	var outer := reference_radius_world + sector_thickness_world * 0.5
	var half_angle := deg_to_rad(sector_half_angle_deg)
	var radius := inner + dot_spacing_world * 0.5
	var last_radius := outer - dot_spacing_world * 0.5
	while radius <= last_radius + 0.001:
		var arc_step := dot_spacing_world / radius
		var count := int(floor(half_angle / arc_step + 0.0001))
		for k in range(-count, count + 1):
			var angle := float(k) * arc_step
			_dot_offsets.append(Vector2(cos(angle), sin(angle)) * radius)
		radius += dot_spacing_world


## One descriptor per enemy radar that currently detects the player. `steady`
## means that enemy radar has us as its level-4 target (constant full alpha).
func get_active_rings() -> Array[Dictionary]:
	var rings: Array[Dictionary] = []
	if _player == null or not is_instance_valid(_player) or not bool(_player.get("alive")):
		return rings
	for raw_source in _sources:
		if not (raw_source is Dictionary):
			continue
		var source: Dictionary = raw_source
		var radar := source.get("radar") as Node
		var emitter := source.get("emitter") as Node2D
		if radar == null or not is_instance_valid(radar) or emitter == null or not is_instance_valid(emitter):
			continue
		if not bool(emitter.get("alive")):
			continue
		var snapshots: Array = radar.call("get_snapshots")
		var active_snapshot: Dictionary = {}
		for raw_snapshot in snapshots:
			var snapshot: Dictionary = raw_snapshot
			# A 5v5 enemy radar has many blue targets. Only its snapshot for the
			# human player counts toward the human's own RWR.
			if snapshot.get("target") != _player:
				continue
			if bool(snapshot.get("ghost", false)):
				continue
			active_snapshot = snapshot
			break
		if active_snapshot.is_empty():
			continue
		var direction: Vector2 = emitter.global_position - _player.global_position
		if direction.is_zero_approx():
			continue
		var level := int(active_snapshot.get("level", 1))
		rings.append({
			"emitter": emitter,
			"radar": radar,
			"level": level,
			"steady": level >= 4 or bool(active_snapshot.get("locked", false)),
			"bearing": direction.angle(),
		})
	return rings


func _process(delta: float) -> void:
	var rings := get_active_rings()
	var has_breathing := false
	for ring in rings:
		if not bool(ring["steady"]):
			has_breathing = true
			break
	if has_breathing:
		if _breathing_active:
			_breath_time += delta
		else:
			_breath_time = 0.0
		_breathing_active = true
	else:
		_breathing_active = false
		_breath_time = 0.0
	# White-ring audio follows the legacy RwrHud cadence, independent of
	# whether the rings are breathing or all steady (level-4 locked).
	var warning_active := not rings.is_empty()
	if warning_active:
		if not _warning_active:
			_warning_active = true
			_warning_time = 0.0
			_next_tone_time = maxf(breath_period_s, 0.001) * 0.5
		else:
			_warning_time += delta
			var tone_period := maxf(breath_period_s, 0.001)
			while _warning_time >= _next_tone_time:
				lock_tone_peak.emit()
				_next_tone_time += tone_period
	else:
		_warning_active = false
		_warning_time = 0.0
		_next_tone_time = 0.0
	queue_redraw()


func get_breath_alpha() -> float:
	if not _breathing_active:
		return 0.0
	var wave := 0.5 - 0.5 * cos(TAU * _breath_time / maxf(breath_period_s, 0.001))
	return lerpf(min_brightness, max_brightness, wave)


func _draw() -> void:
	if _player == null or not is_instance_valid(_player) or not bool(_player.get("alive")):
		return
	var center: Vector2 = _player.global_position
	# Red missile warnings first; all white RWR rings draw over red.
	_draw_missile_warnings(center)
	var rings := get_active_rings()
	if rings.is_empty():
		return
	var breathing_alpha := get_breath_alpha()
	if breathing_alpha <= 0.0:
		breathing_alpha = min_brightness
	for ring in rings:
		var alpha := 1.0 if bool(ring["steady"]) else breathing_alpha
		var color := Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0))
		var base_angle := float(ring["bearing"])
		for offset in _dot_offsets:
			var point := center + offset.rotated(base_angle)
			draw_rect(Rect2(point - Vector2.ONE * dot_size_world * 0.5, Vector2.ONE * dot_size_world), color)


func _draw_missile_warnings(center: Vector2) -> void:
	for missile in get_active_missile_warnings():
		var direction: Vector2 = missile.global_position - _player.global_position
		var bearing := direction.angle()
		var half_angle := deg_to_rad(MISSILE_WARNING_HALF_ANGLE_DEG)
		var left_angle: float = bearing - half_angle
		var right_angle: float = bearing + half_angle
		var left_ray := Vector2(cos(left_angle), sin(left_angle))
		var right_ray := Vector2(cos(right_angle), sin(right_angle))
		var radius: float = missile_warning_inner_radius_world + missile_warning_line_width_world * 0.5
		while radius + missile_warning_line_width_world * 0.5 <= missile_warning_outer_radius_world + 0.0001:
			draw_line(
				center + left_ray * radius,
				center + right_ray * radius,
				GamePalette.BRIGHT_RED,
				missile_warning_line_width_world,
				false
			)
			radius += missile_warning_line_spacing_world


## Same red-warning predicate used by the draw code. BattleAudio reads this to
## drive its single legacy missile_warning_loop.wav voice, so every red wedge
## (any hostile active-radar missile across all managers) owns the warning loop.
func has_active_missile_warning() -> bool:
	return not get_active_missile_warnings().is_empty()


func get_active_missile_warnings() -> Array[Node2D]:
	var active: Array[Node2D] = []
	if _player == null or not is_instance_valid(_player) or not bool(_player.get("alive")):
		return active
	var managers: Array = []
	if not _enemy_missile_managers.is_empty():
		managers = _enemy_missile_managers
	elif _enemy_missiles != null:
		managers = [_enemy_missiles]
	for manager in managers:
		if manager == null or not is_instance_valid(manager) or not manager.has_method("get_active_radar_threats"):
			continue
		var threats: Array = manager.call("get_active_radar_threats")
		for raw_missile in threats:
			var missile := raw_missile as Node2D
			if missile == null or not is_instance_valid(missile):
				continue
			if (missile.global_position - _player.global_position).is_zero_approx():
				continue
			active.append(missile)
	return active
