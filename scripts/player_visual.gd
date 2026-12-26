extends Node2D

## Own-aircraft visual compensation.
##
## The aircraft is a point mass; its sprite and exhaust are only a symbol and
## must keep the same on-screen size at every camera zoom. This node groups the
## Body and ExhaustFlame sprites, while the Camera2D, Radar and minimap/UI read
## PlayerFighter's unscaled transform. Scaling this visual container by
## base_zoom / camera.zoom keeps the player symbol at a fixed screen pixel
## size (1.6 px per sprite pixel), independent of the camera zoom.

@export var camera_path: NodePath = NodePath("../Camera2D")
@export var base_zoom: float = 1.6

var _camera: Camera2D


func _ready() -> void:
	_camera = get_node_or_null(camera_path) as Camera2D
	if _camera == null:
		push_warning("PlayerVisual: camera node not found at %s" % str(camera_path))
	_apply_inverse_zoom()


func _process(_delta: float) -> void:
	_apply_inverse_zoom()


func _apply_inverse_zoom() -> void:
	if _camera == null:
		return
	scale = Vector2(
		base_zoom / maxf(_camera.zoom.x, 0.001),
		base_zoom / maxf(_camera.zoom.y, 0.001)
	)
