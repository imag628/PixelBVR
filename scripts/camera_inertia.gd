extends Camera2D

## Inertial camera follow for the battle view.
##
## The camera is no longer a rigid child of the aircraft. It is a world-space
## Camera2D whose centre is a second-order spring-damper chasing the target's
## world position:
##     accel = (target - camera) * omega^2 - velocity * 2*zeta*omega
## With follow_period_seconds=4.0 and damping_ratio=0.75 the steady straight-line
## lag is about 17 world px (~84 screen px at the 4.96x battle zoom); during a
## turn the camera keeps some of its previous velocity, so the aircraft slides
## toward the inside of the turn relative to the camera centre.
##
## Camera zoom/rotation stay untouched: zoom remains the scene's 4.96 (1.5x the
## old 3.3066667 reference zoom) and
## ignore_rotation=true. Only the camera's world position is inertial. HUD text
## is screen-space; aircraft-relative markers are world-space and continue to
## follow the aircraft itself (not the camera).

@export var target_path: NodePath
## Natural period of the soft-follow spring. Larger = floatier camera.
@export_range(0.5, 12.0, 0.1) var follow_period_seconds: float = 4.0
## 1.0 = critically damped; below 1 keeps a little momentum after a turn/stop.
@export_range(0.1, 2.0, 0.05) var damping_ratio: float = 0.75
## Safety clamp on camera-to-aircraft separation in world pixels.
@export var max_lag_world_px: float = 72.0
## A target jump larger than this (spawn/restart/test teleport) snaps the camera
## immediately instead of flying across the map.
@export var teleport_snap_world_px: float = 300.0

var _target: Node2D
var _velocity_world: Vector2 = Vector2.ZERO
## Baseline set-up values. Debug view mode can temporarily retarget the camera
## at another aircraft or a whole-map overview without destroying this state.
var _base_target: Node2D
var _base_zoom: Vector2 = Vector2.ONE
var _overview_active: bool = false


func _ready() -> void:
	_target = get_node_or_null(target_path) as Node2D
	_base_target = _target
	_base_zoom = zoom
	rotation = 0.0
	if _target != null and is_instance_valid(_target):
		global_position = _target.global_position
		_velocity_world = Vector2.ZERO
	elif _target == null:
		push_warning("CameraInertia: target not found at %s" % str(target_path))


func _physics_process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target) or delta <= 0.0:
		return
	var target_position: Vector2 = _target.global_position
	var to_target := target_position - global_position
	if to_target.length() >= teleport_snap_world_px:
		global_position = target_position
		_velocity_world = Vector2.ZERO
		return
	var omega := TAU / maxf(follow_period_seconds, 0.1)
	var stiffness := omega * omega
	var damping := 2.0 * damping_ratio * omega
	# Substep so the spring stays stable even if a frame is longer than 1/60 s.
	var remaining := delta
	while remaining > 0.000001:
		var step := minf(remaining, 1.0 / 120.0)
		to_target = target_position - global_position
		var acceleration := to_target * stiffness - _velocity_world * damping
		_velocity_world += acceleration * step
		global_position += _velocity_world * step
		remaining -= step
	to_target = target_position - global_position
	if to_target.length() > max_lag_world_px:
		global_position = target_position - to_target.normalized() * max_lag_world_px


## Current camera-centre lag: positive points from camera centre toward aircraft.
func get_lag_world() -> Vector2:
	if _target != null and is_instance_valid(_target):
		return _target.global_position - global_position
	return Vector2.ZERO


func get_camera_velocity_world() -> Vector2:
	return _velocity_world


## Debug-only view switching. Normal gameplay never calls these methods.
## Retargeting snaps once so switching aircraft never flies the camera across
## the map; subsequent frames use the same spring/damping as the normal view.
func debug_follow(target: Node2D) -> void:
	if target == null or not is_instance_valid(target):
		return
	_overview_active = false
	_target = target
	zoom = _base_zoom
	global_position = target.global_position
	_velocity_world = Vector2.ZERO


## Debug-only whole-map view: hold the camera fixed at the map centre with the
## supplied zoom and stop following any aircraft.
func debug_overview(center: Vector2, zoom_value: float) -> void:
	_overview_active = true
	_target = null
	global_position = center
	zoom = Vector2(zoom_value, zoom_value)
	_velocity_world = Vector2.ZERO


## Restore the scene-authored follow target and zoom. Used when leaving debug
## view or when debug mode is turned off.
func restore_default_view() -> void:
	_overview_active = false
	_target = _base_target
	zoom = _base_zoom
	if _target != null and is_instance_valid(_target):
		global_position = _target.global_position
	_velocity_world = Vector2.ZERO


func is_debug_overview() -> bool:
	return _overview_active
