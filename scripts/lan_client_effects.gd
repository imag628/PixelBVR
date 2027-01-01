extends Node2D

## Client-only white cannon tracers from snapshot bullet positions.

const WHITE := Color(0.96, 0.97, 0.99, 1.0)
## Between 30Hz snapshots, tracer heads advance by their authoritative velocity.
const MAX_EXTRAPOLATION_SECONDS := 0.08

var _bullets: Array = []
var _snapshot_msec: int = 0


func set_bullets(bullets: Array) -> void:
	_bullets = bullets
	_snapshot_msec = Time.get_ticks_msec()
	queue_redraw()


func _process(_delta: float) -> void:
	if not _bullets.is_empty():
		queue_redraw()


func get_bullet_positions(now_msec: int = -1) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var age := _extrapolation_age(now_msec)
	for bullet in _bullets:
		var pos: Vector2 = bullet.get("position", Vector2.ZERO)
		var vel: Vector2 = bullet.get("velocity", Vector2.ZERO)
		out.append(pos + vel * age)
	return out


func _extrapolation_age(now_msec: int = -1) -> float:
	var now := Time.get_ticks_msec() if now_msec < 0 else now_msec
	return clampf(float(now - _snapshot_msec) / 1000.0, 0.0, MAX_EXTRAPOLATION_SECONDS)


func _draw() -> void:
	var age := _extrapolation_age()
	for bullet in _bullets:
		var pos: Vector2 = bullet.get("position", Vector2.ZERO)
		var vel: Vector2 = bullet.get("velocity", Vector2.ZERO)
		if vel.is_zero_approx():
			continue
		pos += vel * age
		draw_line(pos - vel.normalized() * 4.0, pos, WHITE, 1.0, false)
