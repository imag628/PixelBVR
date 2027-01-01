extends Node2D

## Client-side visual/threat proxy for one host-authoritative missile.

const TEX_BOOST := preload("res://assets/sprites/aim_120d_boost.png")
const TEX_GLIDE := preload("res://assets/sprites/aim_120d_glide.png")
const MISSILE_WORLD_VISUAL_SCALE := 0.09

var owner_side: String = "host"
var powered: bool = true
var active_radar: bool = false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func is_active_radar_threat() -> bool:
	return active_radar


func apply_snapshot(pos: Vector2, rot: float, is_powered: bool, is_active_radar: bool) -> void:
	global_position = pos
	rotation = rot
	if powered != is_powered or active_radar != is_active_radar:
		powered = is_powered
		active_radar = is_active_radar
		queue_redraw()


func _draw() -> void:
	var texture: Texture2D = TEX_BOOST if powered else TEX_GLIDE
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * MISSILE_WORLD_VISUAL_SCALE)
	draw_texture(texture, -texture.get_size() * 0.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
