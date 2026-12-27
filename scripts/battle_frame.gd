extends Control

## Draws a crisp, inset white border around the battle viewport.
## Keeps the frame at screen-pixel resolution, independent of camera zoom.

@export_range(1, 16, 1, "or_greater") var border_width_px: int = 2
@export var border_color: Color = Color(1.0, 1.0, 1.0, 1.0)


func _ready() -> void:
	if AndroidLayout.is_android_layout():
		border_width_px *= 2
	resized.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	var w := float(border_width_px)
	if w <= 0.0:
		return
	# Four filled strips on whole screen pixels: top, bottom, left, right.
	draw_rect(Rect2(0.0, 0.0, size.x, w), border_color)
	draw_rect(Rect2(0.0, size.y - w, size.x, w), border_color)
	draw_rect(Rect2(0.0, w, w, maxf(size.y - w * 2.0, 0.0)), border_color)
	draw_rect(Rect2(size.x - w, w, w, maxf(size.y - w * 2.0, 0.0)), border_color)
