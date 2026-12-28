extends Node2D

## Client-only white cannon tracers from snapshot bullet positions.

const WHITE := Color(0.96, 0.97, 0.99, 1.0)

var _bullets: Array = []


func set_bullets(bullets: Array) -> void:
	_bullets = bullets
	queue_redraw()


func _draw() -> void:
	for bullet in _bullets:
		var pos: Vector2 = bullet.get("position", Vector2.ZERO)
		var vel: Vector2 = bullet.get("velocity", Vector2.ZERO)
		if vel.is_zero_approx():
			continue
		draw_line(pos - vel.normalized() * 4.0, pos, WHITE, 1.0, false)
