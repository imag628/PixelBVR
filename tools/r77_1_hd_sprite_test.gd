extends SceneTree

## HD R-77-1 sprite + per-missile visual scaling regression (2026-12-31):
## 100x132 (4x) pure-white glide silhouette from reference option 3's upper
## side profile, same white body + dark-red boost plume, unified world scale
## 0.09 (60% of the retired 1x missile footprint), and tail anchor.

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("R77_1_HD ", "PASS " if condition else "FAIL ", message)


func _near(a: float, b: float, tol: float = 0.00001) -> bool:
	return absf(a - b) <= tol


func _run() -> void:
	GameConfig.reload()
	var glide_tex: Texture2D = load("res://assets/sprites/r77_1_glide.png")
	var boost_tex: Texture2D = load("res://assets/sprites/r77_1_boost.png")
	_check(glide_tex != null and boost_tex != null and glide_tex.get_size() == Vector2(100, 132) and boost_tex.get_size() == Vector2(100, 132), "R-77-1 boost/glide are both 100x132 (4x the old 25x33 canvas)")
	var glide_img: Image = glide_tex.get_image()
	var boost_img: Image = boost_tex.get_image()
	_check(glide_img.get_format() == Image.FORMAT_RGBA8 and boost_img.get_format() == Image.FORMAT_RGBA8, "both R-77-1 sprites import as RGBA8")
	var glide_white := 0
	var boost_white := 0
	var boost_red := 0
	var glide_other := 0
	var boost_other := 0
	var body_matches := true
	var glide_symmetric := true
	var glide_bbox := [999, 999, -1, -1]
	var boost_bbox := [999, 999, -1, -1]
	for y in range(132):
		for x in range(100):
			var g: Color = glide_img.get_pixel(x, y)
			var b: Color = boost_img.get_pixel(x, y)
			var g_is_white: bool = g.a8 == 255 and g.r8 == 255 and g.g8 == 255 and g.b8 == 255
			var g_clear: bool = g.a8 == 0
			var b_is_white: bool = b.a8 == 255 and b.r8 == 255 and b.g8 == 255 and b.b8 == 255
			var b_is_red: bool = b.a8 == 255 and b.r8 == 139 and b.g8 == 0 and b.b8 == 0
			var b_clear: bool = b.a8 == 0
			if g_is_white:
				glide_white += 1
				glide_bbox[0] = mini(glide_bbox[0], x)
				glide_bbox[1] = mini(glide_bbox[1], y)
				glide_bbox[2] = maxi(glide_bbox[2], x)
				glide_bbox[3] = maxi(glide_bbox[3], y)
			elif not g_clear:
				glide_other += 1
			if b_is_white:
				boost_white += 1
			elif g_is_white:
				body_matches = false
			if b_is_red:
				boost_red += 1
			elif not b_is_white and not b_clear:
				boost_other += 1
			if b_is_white or b_is_red:
				boost_bbox[0] = mini(boost_bbox[0], x)
				boost_bbox[1] = mini(boost_bbox[1], y)
				boost_bbox[2] = maxi(boost_bbox[2], x)
				boost_bbox[3] = maxi(boost_bbox[3], y)
			if g.a8 != glide_img.get_pixel(99 - x, y).a8:
				glide_symmetric = false
	_check(glide_other == 0 and boost_other == 0, "glide is pure white + transparent; boost adds only #8B0000 red")
	_check(glide_white == 660 and boost_white == 660 and boost_red == 82, "glide has 660 white pixels; boost keeps the same body plus 82 red plume pixels")
	_check(body_matches and boost_white == glide_white, "boost and glide share the exact same white body silhouette")
	_check(glide_symmetric, "R-77-1 white silhouette is exactly left/right symmetric about the canvas center")
	_check(glide_bbox == [42, 19, 57, 113], "glide white bbox is (42,19)-(57,113): 16x95 visible body, centered in 100x132")
	_check(boost_bbox == [42, 19, 57, 129], "boost adds red exhaust below to y=129, still inside the 132px canvas")

	var official: Dictionary = GameConfig.get_official_missile("r77_1")
	var rv: Dictionary = official.get("visual", {})
	_check(str(rv.get("boost_sprite", "")) == "res://assets/sprites/r77_1_boost.png" and str(rv.get("glide_sprite", "")) == "res://assets/sprites/r77_1_glide.png", "official R-77-1 uses dedicated r77_1_boost/glide textures")
	_check(_near(float(rv.get("world_scale", 0.0)), 0.09) and _near(float(rv.get("tail_offset_px", 0.0)), 58.0) and _near(float(rv.get("trail_rate", 0.0)), 25.0), "R-77-1 visual config: world_scale 0.09 (20% above half, 60% of legacy footprint), tail_offset_px 58, trail_rate 25")
	var local: Dictionary = GameConfig.get_missile("r77_1")
	var lv: Dictionary = local.get("visual", {})
	_check(str(lv.get("glide_sprite", "")) == "res://assets/sprites/r77_1_glide.png" and _near(float(lv.get("world_scale", 0.0)), 0.09), "local R-77-1 entry gets the same HD visual config")
	var old: Dictionary = GameConfig.get_official_missile("aim_120d")
	var ov: Dictionary = old.get("visual", {})
	_check(str(ov.get("glide_sprite", "")) == "res://assets/sprites/aim_120d_glide.png" and _near(float(ov.get("world_scale", 0.0)), 0.09) and _near(float(ov.get("tail_offset_px", 0.0)), 58.0), "AIM-120D now uses its 4x HD sprites at the unified 0.09 scale and tail offset 58")
	_check(_near(100.0 * 0.09, 25.0 * 0.6 * 0.5 * 1.2) and _near(132.0 * 0.09, 33.0 * 0.6 * 0.5 * 1.2), "100x132 at scale 0.09 is 20% larger than the half-size revision (60% of legacy footprint)")

	var missile: Node2D = (load("res://scripts/missile.gd") as GDScript).new()
	missile.call("apply_config", official)
	root.add_child(missile)
	var visual: Sprite2D = missile.get("_visual")
	_check(visual != null and visual.texture == boost_tex and _near(visual.scale.x, 0.09) and _near(visual.scale.y, 0.09), "missile.gd applies R-77-1 boost texture at 0.09 world scale")
	_check(_near(float(missile.get("visual_world_scale")), 0.09) and _near(float(missile.get("trail_tail_offset_px")), 58.0), "missile.gd loads per-missile visual_world_scale 0.09 and trail_tail_offset_px 58")
	missile.free()
	var aim_missile: Node2D = (load("res://scripts/missile.gd") as GDScript).new()
	aim_missile.call("apply_config", old)
	root.add_child(aim_missile)
	var aim_visual: Sprite2D = aim_missile.get("_visual")
	_check(_near(aim_visual.scale.x, 0.09) and _near(float(aim_missile.get("trail_tail_offset_px")), 58.0) and aim_visual.texture == load("res://assets/sprites/aim_120d_boost.png"), "AIM-120D/missile default uses new 4x boost texture at unified 0.09 scale and 58px tail anchor")
	aim_missile.free()
	print("R77_1_HD RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
