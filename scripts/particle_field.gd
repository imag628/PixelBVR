extends Node2D

## World-space visual-only trail particles. Draws above the static world
## (dust/hatch) and below aircraft/missiles. Particles never move once spawned.
## Pure white = aircraft trail (starts opaque, fades linearly); dark red =
## missile powered phase.

@export var particle_size_px: float = 1.0
@export var aircraft_spawn_radius_px: float = 3.0
@export var aircraft_life_min_s: float = 1.05
@export var aircraft_life_max_s: float = 1.8
@export var missile_spawn_radius_px: float = 2.0
@export var missile_life_min_s: float = 2.0
@export var missile_life_max_s: float = 2.6
@export var max_particles: int = 128

var _particles: Array[Dictionary] = []


func spawn_aircraft_trail(center: Vector2) -> void:
	_spawn(center, GamePalette.WHITE, aircraft_spawn_radius_px, aircraft_life_min_s, aircraft_life_max_s)


func spawn_missile(center: Vector2) -> void:
	_spawn(center, GamePalette.DARK_RED, missile_spawn_radius_px, missile_life_min_s, missile_life_max_s)


func clear_particles() -> void:
	_particles.clear()
	queue_redraw()


func get_particle_count() -> int:
	return _particles.size()


func _spawn(center: Vector2, color: Color, radius: float, life_min: float, life_max: float) -> void:
	if _particles.size() >= max_particles:
		return
	var angle := randf() * TAU
	var distance := radius * sqrt(randf())
	var position := center + Vector2(cos(angle), sin(angle)) * distance
	_particles.append({
		"position": position,
		"age": 0.0,
		"lifetime": randf_range(life_min, life_max),
		"color": color,
	})
	queue_redraw()


func _process(delta: float) -> void:
	if _particles.is_empty():
		return
	var index := 0
	while index < _particles.size():
		var particle: Dictionary = _particles[index]
		particle["age"] = float(particle["age"]) + delta
		if float(particle["age"]) >= float(particle["lifetime"]):
			_particles.remove_at(index)
		else:
			index += 1
	queue_redraw()


func _draw() -> void:
	var half := particle_size_px * 0.5
	for particle in _particles:
		var lifetime := float(particle["lifetime"])
		var alpha := clampf(1.0 - float(particle["age"]) / maxf(lifetime, 0.0001), 0.0, 1.0)
		if alpha <= 0.0:
			continue
		var color: Color = particle["color"]
		color.a = alpha
		var position: Vector2 = particle["position"]
		draw_rect(Rect2(position - Vector2(half, half), Vector2(particle_size_px, particle_size_px)), color)
