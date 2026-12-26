extends Node2D

## World-space pixel explosion for a destroyed aircraft. It lives in the
## particle layer (z_index = -2, below world features, missiles and aircraft).
## The destroyed aircraft is hidden on the same frame, so the explosion is not
## covered by an empty aircraft. spawn_explosion() is reusable for future
## player-aircraft destruction.

@export var flash_duration_s: float = 0.12
@export var flash_max_half_width_world_px: float = 8.0
@export var flash_arm_half_thickness_world_px: float = 2.0
@export var smoke_delay_max_s: float = 0.08
@export var max_effects: int = 512

var _effects: Array[Dictionary] = []


func clear_effects() -> void:
	_effects.clear()
	queue_redraw()


func get_effect_count() -> int:
	return _effects.size()


func spawn_explosion(center: Vector2) -> void:
	var origin := Vector2(round(center.x), round(center.y))
	_add_effect({
		"kind": "flash",
		"position": origin,
		"age": 0.0,
		"lifetime": flash_duration_s,
	})
	for i in range(randi_range(16, 24)):
		_spawn_spark(origin)
	for i in range(randi_range(6, 10)):
		_spawn_debris(origin)
	for i in range(randi_range(12, 20)):
		_spawn_smoke(origin)
	queue_redraw()


func _add_effect(effect: Dictionary) -> void:
	if _effects.size() >= max_effects:
		return
	_effects.append(effect)


func _random_direction() -> Vector2:
	var angle := randf() * TAU
	return Vector2(cos(angle), sin(angle))


func _spawn_spark(origin: Vector2) -> void:
	var direction := _random_direction()
	_add_effect({
		"kind": "spark",
		"position": origin,
		"velocity": direction * randf_range(65.0, 110.0),  # world px/s
		"age": 0.0,
		"lifetime": randf_range(0.25, 0.45),
		"length": randf_range(2.0, 4.0),
		"color": GamePalette.DARK_RED,
	})


func _spawn_debris(origin: Vector2) -> void:
	var direction := _random_direction()
	var size: Vector2 = Vector2(1.0, 2.0) if randf() < 0.5 else Vector2(2.0, 2.0)
	_add_effect({
		"kind": "debris",
		"position": origin + direction * randf_range(0.0, 2.5),
		"velocity": direction * randf_range(55.0, 110.0),
		"drag": 2.2,
		"age": 0.0,
		"lifetime": randf_range(0.35, 0.8),
		"size": size,
		"color": GamePalette.WHITE if randf() < 0.5 else GamePalette.GRAY_50,
	})


func _spawn_smoke(origin: Vector2) -> void:
	var direction := _random_direction()
	_add_effect({
		"kind": "smoke",
		"position": origin + direction * randf_range(0.0, 4.0),
		"velocity": direction * randf_range(8.0, 22.0),
		"age": -randf_range(0.0, smoke_delay_max_s),
		"lifetime": randf_range(0.7, 1.1),
		"start_size": 2.0,
		"end_size": randf_range(3.5, 4.0),
		"color": GamePalette.GRAY_50,
	})


func _process(delta: float) -> void:
	if _effects.is_empty():
		return
	var index := 0
	while index < _effects.size():
		var effect: Dictionary = _effects[index]
		var age := float(effect["age"]) + delta
		effect["age"] = age
		if age >= float(effect["lifetime"]):
			_effects.remove_at(index)
			continue
		if age >= 0.0 and effect.has("velocity"):
			var position: Vector2 = effect["position"]
			var velocity: Vector2 = effect["velocity"]
			position += velocity * delta
			effect["position"] = position
			if effect.has("drag"):
				velocity *= exp(-float(effect["drag"]) * delta)
				effect["velocity"] = velocity
		_effects[index] = effect
		index += 1
	queue_redraw()


func _draw() -> void:
	if _effects.is_empty():
		return
	# Back-to-front inside the explosion layer: smoke, debris, embers, flash.
	for kind in ["smoke", "debris", "spark", "flash"]:
		for effect in _effects:
			if str(effect["kind"]) != kind:
				continue
			if float(effect["age"]) < 0.0:
				continue
			match kind:
				"smoke":
					_draw_smoke(effect)
				"debris":
					_draw_debris(effect)
				"spark":
					_draw_spark(effect)
				"flash":
					_draw_flash(effect)


func _fade(effect: Dictionary) -> float:
	return clampf(1.0 - float(effect["age"]) / maxf(float(effect["lifetime"]), 0.0001), 0.0, 1.0)


func _draw_smoke(effect: Dictionary) -> void:
	var alpha := _fade(effect)
	if alpha <= 0.0:
		return
	var progress := clampf(float(effect["age"]) / maxf(float(effect["lifetime"]), 0.0001), 0.0, 1.0)
	var size: float = roundf(lerpf(float(effect["start_size"]), float(effect["end_size"]), progress))
	var color: Color = effect["color"]
	color.a = alpha
	var position: Vector2 = effect["position"]
	draw_rect(Rect2(Vector2(round(position.x - size * 0.5), round(position.y - size * 0.5)), Vector2(size, size)), color)


func _draw_debris(effect: Dictionary) -> void:
	var alpha := _fade(effect)
	if alpha <= 0.0:
		return
	var color: Color = effect["color"]
	color.a = alpha
	var position: Vector2 = effect["position"]
	var size: Vector2 = effect["size"]
	draw_rect(Rect2(Vector2(round(position.x - size.x * 0.5), round(position.y - size.y * 0.5)), size), color)


func _draw_spark(effect: Dictionary) -> void:
	var alpha := _fade(effect)
	if alpha <= 0.0:
		return
	var color: Color = effect["color"]
	color.a = alpha
	var position: Vector2 = effect["position"]
	var velocity: Vector2 = effect["velocity"]
	var direction := velocity.normalized()
	if direction.is_zero_approx():
		return
	var length: float = float(effect["length"]) * alpha
	draw_line(position - direction * length, position, color, 1.0, false)


func _draw_flash(effect: Dictionary) -> void:
	var alpha := _fade(effect)
	if alpha <= 0.0:
		return
	var progress := clampf(float(effect["age"]) / maxf(float(effect["lifetime"]), 0.0001), 0.0, 1.0)
	var half_width: float = lerpf(flash_max_half_width_world_px, 2.0, progress)
	var half_thickness: float = lerpf(flash_arm_half_thickness_world_px, 0.8, progress)
	var position: Vector2 = effect["position"]
	var color := Color(1.0, 1.0, 1.0, alpha)
	# A pixel-aligned plus-shaped burst, shrinking quickly to its core.
	var horizontal := Rect2(
		Vector2(round(position.x - half_width), round(position.y - half_thickness)),
		Vector2(round(half_width * 2.0), round(half_thickness * 2.0))
	)
	var vertical := Rect2(
		Vector2(round(position.x - half_thickness), round(position.y - half_width)),
		Vector2(round(half_thickness * 2.0), round(half_width * 2.0))
	)
	draw_rect(horizontal, color)
	draw_rect(vertical, color)
