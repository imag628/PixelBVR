extends Node2D

## Aircraft visual (body + exhaust) with a **fixed world-space size**.
##
## The sprite is a symbol for the point-mass aircraft, but its physical size is
## now fixed in world pixels rather than compensated for the camera zoom. At the
## reference camera zoom (3.306666667) the old screen-constant visual used
## 1.6 screen pixels per art pixel; baking that into a world scale keeps the
## current look while allowing future cameras/zooms to change its screen size.
##
## Do not read Camera2D here: multiple/local views must not alter world size.

const REFERENCE_CAMERA_ZOOM := 3.306666667
## Former screen-constant pixels per sprite pixel at REFERENCE_CAMERA_ZOOM.
const REFERENCE_SCREEN_SCALE := 1.6
## Resulting fixed world-space scale (~0.483871).
@export var world_scale: float = REFERENCE_SCREEN_SCALE / REFERENCE_CAMERA_ZOOM


func _ready() -> void:
	_apply_world_scale()


func _apply_world_scale() -> void:
	scale = Vector2(world_scale, world_scale)
