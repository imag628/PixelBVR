extends SceneTree

## HD Su-35S sprite regression (2026-12-30):
## dedicated 188x188 white/transparent sprite, store-free reference outline,
## same canvas/pivot/scale as the HD F-35A, and official config wiring.

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("SU35S_HD ", "PASS " if condition else "FAIL ", message)


func _near(a: float, b: float, tol: float = 0.0001) -> bool:
	return absf(a - b) <= tol


func _run() -> void:
	GameConfig.reload()
	var texture: Texture2D = load("res://assets/sprites/player_su35s.png")
	_check(texture != null and texture.get_size() == Vector2(188, 188), "player_su35s.png is a 188x188 dedicated sprite")
	var image: Image = texture.get_image()
	_check(image != null and image.get_format() == Image.FORMAT_RGBA8, "Su-35S HD sprite imports as RGBA8")
	var partial_alpha := false
	var opaque_nonwhite := false
	var asymmetric := false
	var opaque_count := 0
	var min_x := 999
	var min_y := 999
	var max_x := -1
	var max_y := -1
	if image != null:
		for y in range(image.get_height()):
			for x in range(image.get_width()):
				var c: Color = image.get_pixel(x, y)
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
				if c.a8 != image.get_pixel(187 - x, y).a8:
					asymmetric = true
	_check(not partial_alpha and not opaque_nonwhite, "Su-35S HD sprite palette is opaque pure white + transparent only")
	_check(not asymmetric, "Su-35S HD sprite is exactly pixel-symmetric about the canvas center x=93.5")
	_check(opaque_count == 6448, "Su-35S HD sprite has 6448 visible pixels (symmetric store-free silhouette + canopy + two straight tail lines, no nozzle holes)")
	_check(min_x == 35 and min_y == 8 and max_x == 152 and max_y == 179, "Su-35S HD sprite bbox is (35,8)-(152,179), same 118x172 footprint as HD F-35A")

	var player_script: GDScript = load("res://scripts/player_visual.gd")
	var player_visual: Node2D = player_script.new()
	var expected_scale := 1.6 / (3.306666667 * 4.0)
	_check(_near(float(player_visual.get("world_scale")), expected_scale), "Su-35S uses the same 1/4 HD world scale as F-35A")
	player_visual.free()
	var f35tex: Texture2D = load("res://assets/sprites/player_f35.png")
	_check(f35tex.get_size() == Vector2(188, 188) and texture != f35tex, "Su-35S has its own texture, distinct from the F-35A texture")

	var su35: Dictionary = GameConfig.get_official_aircraft("su35s")
	_check(str(su35.get("visual", {}).get("aircraft_sprite", "")) == "res://assets/sprites/player_su35s.png", "official Su-35S loads res://assets/sprites/player_su35s.png")
	print("SU35S_HD RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
