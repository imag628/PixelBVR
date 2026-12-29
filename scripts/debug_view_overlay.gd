extends Control

## Debug-only viewport overlay: current-view label, and screen-sized aircraft
## markers while the camera is in whole-map overview. Lives in a CanvasLayer of
## the rendered battle/battle-view viewport so it is not affected by camera zoom.

var camera: Camera2D
var controller: Node


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2.ZERO
	set_process(true)


func _process(_delta: float) -> void:
	if camera == null or not is_instance_valid(camera) or controller == null or not is_instance_valid(controller):
		return
	var viewport := camera.get_viewport()
	if viewport != null:
		size = Vector2(viewport.get_visible_rect().size)
	visible = GameSettings.debug_mode and bool(controller.call("is_debug_active"))
	if visible:
		queue_redraw()


func _draw() -> void:
	if camera == null or controller == null or not GameSettings.debug_mode:
		return
	var label := str(controller.call("get_view_label"))
	var text_color := Color(1, 1, 1, 0.92)
	var heading := Loc.t("DEBUG VIEW: %s  [V]", [label])
	var heading_width := UiFont.text_width(heading, 4.0)
	UiFont.draw_top_left(self, heading, Vector2(maxf(24.0, (size.x - heading_width) * 0.5), 20.0), 4.0, text_color)
	if not bool(controller.call("is_map_view")):
		return
	var aircraft = controller.call("get_aircraft_nodes")
	var labels = controller.call("get_aircraft_labels")
	var view_rect := Rect2(Vector2.ZERO, size)
	for index in range(aircraft.size()):
		var plane = aircraft[index]
		if plane == null or not is_instance_valid(plane) or not bool(plane.get("alive")):
			continue
		var screen_position: Vector2 = camera.get_canvas_transform() * plane.global_position
		if not view_rect.grow(16.0).has_point(screen_position):
			continue
		# Fixed pixel-size marker: aircraft sprites are sub-pixel at map zoom.
		draw_circle(screen_position, 7.0, Color(1, 1, 1, 0.95))
		draw_circle(screen_position, 4.6, Color(0, 0, 0, 1))
		draw_circle(screen_position, 2.8, Color(1, 1, 1, 0.95))
		var label_text := Loc.tr_display(str(labels[index])) if index < labels.size() else str(plane.name)
		UiFont.draw_top_left(self, label_text, screen_position + Vector2(10.0, -14.0), 3.0, text_color)
