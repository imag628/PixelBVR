extends Control

## Screen-space text for the new player radar (RADAR TEST and formal
## Classic/Quickstart single-player).
##
## No active fourth -> show current cursor (level 3) distance only.
## Active fourth -> show its distance regardless of cursor position.
## Only a level-4 target/ghost shows the model name. GHOST alpha comes from the
## radar snapshot (5 s linear fade); there is no separate lock-line timer here.

@export var player_path: NodePath
@export var radar_system_path: NodePath
@export var pixel_scale: float = 7.0
@export var distance_vertical_fraction: float = 0.75
@export var target_name_pixel_scale: float = 4.0
@export var target_name_gap_px: float = 10.0

var _player: Node2D
var _radar_system: Node


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_player = get_node_or_null(player_path) as Node2D
	_radar_system = get_node_or_null(radar_system_path)
	if _player == null or _radar_system == null:
		push_warning("RadarReadoutHud: missing player or radar system")


func _process(_delta: float) -> void:
	if _player != null and _radar_system != null:
		queue_redraw()


func _draw() -> void:
	if _player == null or _radar_system == null or not is_instance_valid(_player) or not bool(_player.get("alive")):
		return
	var snapshot: Dictionary = _radar_system.call("get_display_snapshot")
	if not bool(snapshot.get("visible", false)):
		return
	var alpha := clampf(float(snapshot.get("alpha", 1.0)), 0.0, 1.0)
	if alpha <= 0.0:
		return
	var color := Color(1.0, 1.0, 1.0, alpha)
	var target_world: Vector2 = snapshot["position"]
	var distance_km := _player.global_position.distance_to(target_world) / GameUnits.PIXELS_PER_KM
	var text := "%.1f KM" % distance_km
	var glyph_height := UiFont.pixel_height(pixel_scale)
	var text_width := UiFont.text_width(text, pixel_scale)
	var text_origin := Vector2(
		size.x * 0.5 - text_width * 0.5,
		size.y * distance_vertical_fraction - glyph_height * 0.5
	)
	_draw_text(text, text_origin, color)
	if int(snapshot.get("level", 0)) != 4:
		return
	var target_name := _display_model_name(str(snapshot.get("target_name", "")))
	if target_name.is_empty():
		return
	var name_scale := target_name_pixel_scale
	var name_height := UiFont.pixel_height(name_scale)
	var name_width := UiFont.text_width(target_name, name_scale)
	var distance_bottom := size.y * distance_vertical_fraction + glyph_height * 0.5
	var name_center_y := distance_bottom + target_name_gap_px + name_height * 0.5
	var name_origin := Vector2(
		size.x * 0.5 - name_width * 0.5,
		name_center_y - name_height * 0.5
	)
	_draw_text(target_name, name_origin, color, name_scale)


func _display_model_name(raw_name: String) -> String:
	return raw_name.strip_edges().to_upper()


func _draw_text(text: String, origin: Vector2, color: Color, glyph_scale: float = pixel_scale) -> void:
	UiFont.draw_top_left(self, text, origin, glyph_scale, color)
