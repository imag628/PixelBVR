extends Node2D

## Static, purely visual features of the 100 x 100 km battle world:
##   * a 50%-grey (#808080) dust dot at every whole kilometre inside the map, and
##   * a 4 km wide dark-red diagonal hatch band just inside every map edge, and
##   * a thick solid dark-red frame on the true map boundary.
## Neither feature has any collision or gameplay logic; they only give the
## pilot a fixed reference for speed and for the upcoming boundary-danger rule.

@export_range(8.0, 96.0, 1.0) var hatch_spacing_px: float = 32.0
@export_range(1.0, 24.0, 0.5) var hatch_stripe_width_px: float = 6.0
@export_range(1.0, 8.0, 0.5) var dust_size_px: float = 2.0
@export_range(4.0, 200.0, 1.0) var boundary_edge_width_px: float = 24.0


func _ready() -> void:
	queue_redraw()


func _draw() -> void:
	var map_size := GameUnits.MAP_SIZE
	var band := GameUnits.km_to_world_pixels(GameUnits.BOUNDARY_BAND_KM)

	# Four non-overlapping strips form the full 4 km inner border.
	_draw_hatch(Rect2(0.0, 0.0, map_size.x, band))
	_draw_hatch(Rect2(0.0, map_size.y - band, map_size.x, band))
	_draw_hatch(Rect2(0.0, band, band, map_size.y - band * 2.0))
	_draw_hatch(Rect2(map_size.x - band, band, band, map_size.y - band * 2.0))

	# Interior whole-kilometre grid: 1..99 km on both axes (99 x 99 dots).
	var step := GameUnits.km_to_world_pixels(GameUnits.DUST_SPACING_KM)
	var count_per_axis := int(GameUnits.MAP_SIZE_KM.x / GameUnits.DUST_SPACING_KM)
	var half := dust_size_px * 0.5
	for ix in range(1, count_per_axis):
		var x := float(ix) * step - half
		for iy in range(1, count_per_axis):
			draw_rect(Rect2(x, float(iy) * step - half, dust_size_px, dust_size_px), GamePalette.GRAY_50)

	# True map boundary: a thick solid dark-red frame on the outer rim, drawn
	# last so it reads clearly over the diagonal warning hatch.
	var edge := boundary_edge_width_px
	var red := GamePalette.DARK_RED
	draw_rect(Rect2(0.0, 0.0, map_size.x, edge), red)
	draw_rect(Rect2(0.0, map_size.y - edge, map_size.x, edge), red)
	draw_rect(Rect2(0.0, edge, edge, map_size.y - edge * 2.0), red)
	draw_rect(Rect2(map_size.x - edge, edge, edge, map_size.y - edge * 2.0), red)


func _draw_hatch(rect: Rect2) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var spacing := maxf(hatch_spacing_px, 1.0)
	var color := GamePalette.DARK_RED
	var c := floorf((rect.position.x - rect.end.y) / spacing) * spacing
	var c_max := rect.end.x - rect.position.y
	while c <= c_max:
		var y_start := maxf(rect.position.y, rect.position.x - c)
		var y_end := minf(rect.end.y, rect.end.x - c)
		if y_end > y_start:
			draw_line(Vector2(c + y_start, y_start), Vector2(c + y_end, y_end), color, hatch_stripe_width_px, false)
		c += spacing
