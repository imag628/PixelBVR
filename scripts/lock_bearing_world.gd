extends Node2D

## World-space carrier-lock bearing line around the player aircraft.
##
## Formerly a fixed screen-space 180px/4px line in LockHud. Now fixed in WORLD
## units inside the battle World: it starts at the live aircraft world position,
## points at the tracker's lock/ghost snapshot, and is transformed by whatever
## camera views the world. Moving/zooming a camera therefore never changes its
## offset or size relative to the aircraft. LOCKED: white solid line; GHOST:
## same fade as LockHud's distance/name text (2 s). No visible snapshot: nothing.

const REFERENCE_CAMERA_ZOOM := 3.306666667

@export var player_path: NodePath
@export var tracker_path: NodePath
@export var ghost_fade_seconds: float = 2.0
## Formerly 180px on screen at the reference zoom.
@export var bearing_line_length_world: float = 180.0 / REFERENCE_CAMERA_ZOOM
## Formerly 4px on screen at the reference zoom.
@export var bearing_line_width_world: float = 4.0 / REFERENCE_CAMERA_ZOOM

var _player: Node2D
var _tracker: Node


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node2D
	_tracker = get_node_or_null(tracker_path)
	if _player == null or _tracker == null:
		push_warning("LockBearing: missing player or tracker node")


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if _player == null or _tracker == null:
		return
	var snapshot: Dictionary = _tracker.call("get_display_snapshot")
	if not bool(snapshot.get("visible", false)):
		return
	var state := int(snapshot["state"])
	var alpha := 1.0
	if state == 2:
		alpha = clampf(1.0 - float(snapshot["ghost_age"]) / ghost_fade_seconds, 0.0, 1.0)
	if alpha <= 0.0:
		return
	var color := Color(1.0, 1.0, 1.0, alpha)
	# World coordinates inside the battle World.
	var origin: Vector2 = _player.global_position
	var target_world: Vector2 = snapshot["position"]
	var direction := target_world - origin
	if direction.is_zero_approx():
		direction = Vector2.UP.rotated(_player.global_rotation)
	direction = direction.normalized()
	draw_line(origin, origin + direction * bearing_line_length_world, color, bearing_line_width_world, false)
