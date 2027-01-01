extends Node2D

## Aircraft visual (body only) with a **fixed world-space size**.
##
## The sprite is a symbol for the point-mass aircraft, but its physical size is
## now fixed in world pixels rather than compensated for the camera zoom. At the
## reference camera zoom (3.306666667) the old screen-constant visual used
## 1.6 screen pixels per 1x art pixel. The HD sprite canvas is 4x larger on
## each axis (188x188 instead of 47x47), so the display scale is divided by 4.
##
## Do not read Camera2D here: multiple/local views must not alter world size.

const REFERENCE_CAMERA_ZOOM := 3.306666667
## Former screen-constant pixels per sprite pixel at REFERENCE_CAMERA_ZOOM.
const REFERENCE_SCREEN_SCALE := 1.6
## assets/sprites/player_f35.png is a 188x188 canvas (4x the old 47x47 art canvas).
const SPRITE_CANVAS_SCALE := 4.0
## Resulting fixed world-space scale (~0.120968); 188*scale == 47*old scale.
@export var world_scale: float = REFERENCE_SCREEN_SCALE / (REFERENCE_CAMERA_ZOOM * SPRITE_CANVAS_SCALE)


func _ready() -> void:
	_apply_world_scale()


func _apply_world_scale() -> void:
	scale = Vector2(world_scale, world_scale)
