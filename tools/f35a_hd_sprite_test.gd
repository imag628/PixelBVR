extends SceneTree

## HD F-35A sprite regression (2026-12-30):
## 188x188 reference-based redraw, pure white/transparent palette, same world
## footprint after the 1/4 display scale (still shared by the Su-35S placeholder).

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("F35A_HD ", "PASS " if condition else "FAIL ", message)


func _near(a: float, b: float, tol: float = 0.00001) -> bool:
	return absf(a - b) <= tol


func _run() -> void:
	GameConfig.reload()
	var texture: Texture2D = load("res://assets/sprites/player_f35.png")
	_check(texture.get_size() == Vector2(188, 188), "player_f35.png is 188x188 (4x the old 47x47 canvas)")
	var image: Image = texture.get_image()
	_check(image != null and image.get_format() == Image.FORMAT_RGBA8, "HD sprite imports as RGBA8")
	var colors: Dictionary = {}
	var opaque_count := 0
	var partial_alpha := false
	var opaque_nonwhite := false
	var min_x := 999
	var min_y := 999
	var max_x := -1
	var max_y := -1
	if image != null:
		for y in range(image.get_height()):
			for x in range(image.get_width()):
				var c: Color = image.get_pixel(x, y)
				var key := "%s/%s/%s/%s" % [c.r8, c.g8, c.b8, c.a8]
				colors[key] = true
				if c.a8 > 0 and c.a8 < 255:
					partial_alpha = true
				if c.a8 > 0:
					opaque_count += 1
					if c.r8 != 255 or c.g8 != 255 or c.b8 != 255:
						opaque_nonwhite = true
					min_x = mini(min_x, x)
					min_y = mini(min_y, y)
					max_x = maxi(max_x, x)
					max_y = maxi(max_y, y)
	_check(not partial_alpha and not opaque_nonwhite, "HD sprite has only fully transparent pixels and opaque pure-white pixels (no grayscale/AA)")
	_check(opaque_count == 7990, "HD sprite has 7990 visible pixels after clearing the central rear cutouts")
	_check(min_x == 35 and min_y == 8 and max_x == 152 and max_y == 179, "HD sprite visible bbox is (35,8)-(152,179), matching 4x old 29x43 footprint")

	var player_script: GDScript = load("res://scripts/player_visual.gd")
	var player_visual: Node2D = player_script.new()
	var expected_scale := 1.6 / (3.306666667 * 4.0)
	_check(_near(float(player_visual.get("world_scale")), expected_scale), "aircraft world scale is old 0.483871 divided by 4 (~0.120968)")
	_check(_near(float(player_visual.get("world_scale")) * 188.0, 0.483870968 * 47.0), "188px sprite occupies the same world footprint as the old 47px sprite")
	player_visual.free()
	var scene: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	var camera: Camera2D = scene.get_node("BattleView/BattleViewport/World/Camera2D") as Camera2D
	_check(camera.zoom == Vector2(4.96, 4.96), "battle Camera2D zoom is 4.96 (1.5x the old 3.306666667)")
	_check(_near(188.0 * expected_scale * 4.96, 47.0 * 1.6 * 1.5, 0.02), "aircraft canvas on-screen width is exactly 1.5x the old size at the new zoom")
	_check(_near(118.0 * expected_scale * 4.96, 70.8, 0.05), "visible reference-silhouette width at the new zoom is ~70.8 px")
	scene.free()

	var f35: Dictionary = GameConfig.get_official_aircraft("f35a_current")
	_check(str(f35.get("visual", {}).get("aircraft_sprite", "")) == "res://assets/sprites/player_f35.png", "official F-35A uses the new HD texture path")
	var su35: Dictionary = GameConfig.get_official_aircraft("su35s")
	_check(str(su35.get("visual", {}).get("aircraft_sprite", "")) == "res://assets/sprites/player_su35s.png", "Su-35S now points at its own HD texture instead of the F-35A placeholder")
	var backup_path := ProjectSettings.globalize_path("res://tools/art/source_1x/player_f35_47.png")
	_check(FileAccess.file_exists(backup_path), "old 47x47 source is preserved at tools/art/source_1x/player_f35_47.png")
	print("F35A_HD RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
