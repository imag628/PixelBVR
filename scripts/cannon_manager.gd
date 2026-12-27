extends Node2D

## Fixed-forward player cannon. Owns ammo, heat, reload state and in-flight
## point-mass tracer bullets. Cannon stats come from the aircraft JSON. Heat is
## defined by two intuitive aircraft values: burst_duration_seconds (0 -> overheat
## while continuously firing) and full_cool_seconds (full heat -> 0 when idle).
## Bullets spawn exactly at the aircraft point mass and use the global cannon
## proximity fuse radius.

signal cannon_fired()
signal cannon_hit_aircraft(hit_position: Vector2)
signal reload_started(reason: String)
signal reload_finished()

const KMH_TO_WORLD_PX_S := GameUnits.PIXELS_PER_KM / 3600.0
const HEAT_EPSILON := 0.0001
const FIRE_TIMER_EPSILON := 0.0001

@export var player_path: NodePath
@export var enemy_path: NodePath
@export var weapon_state_path: NodePath
@export var fire_rate_per_second: float = 12.0
@export var max_ammo: int = 100
@export var burst_duration_seconds: float = 2.0
@export var full_cool_seconds: float = 3.0
@export var reload_seconds: float = 10.0
@export var muzzle_speed_kmh: float = 3600.0
@export var bullet_lifetime_seconds: float = 2.5
@export var aircraft_id: String = "f35a_current"

## Internal normalized heat scale used by the existing reticle HUD (0..60).
## Derived from the two aircraft durations; not configured directly.
var heat_capacity: float = 60.0
var heat_per_shot: float = 2.5
var cooling_per_second: float = 20.0
var ammo: int = 100
var heat: float = 0.0
var reload_remaining: float = 0.0
## AI trigger intent; set every tick by AIController on either side.
var ai_fire_requested: bool = false
var _bullets: Array[Dictionary] = []
var _player: Node2D
var _enemy: Node2D
var _weapon_state: Node
var _shot_timer: float = 0.0


func _ready() -> void:
	GameSettings.ensure_actions()
	_player = get_node_or_null(player_path) as Node2D
	_enemy = get_node_or_null(enemy_path) as Node2D
	_weapon_state = get_node_or_null(weapon_state_path)
	_apply_aircraft_config()
	_apply_temperature_model()
	ammo = max_ammo
	heat = 0.0
	reload_remaining = 0.0
	if _player == null or _enemy == null:
		push_warning("CannonManager: missing player or enemy node")


func _apply_aircraft_config() -> void:
	var aircraft := GameConfig.get_aircraft(aircraft_id)
	if aircraft.is_empty():
		push_warning("CannonManager: aircraft config '%s' not found" % aircraft_id)
		return
	var cannon: Dictionary = aircraft.get("cannon", {})
	fire_rate_per_second = float(cannon.get("fire_rate_per_second", fire_rate_per_second))
	max_ammo = int(cannon.get("max_ammo", max_ammo))
	burst_duration_seconds = maxf(float(cannon.get("burst_duration_seconds", burst_duration_seconds)), 0.001)
	full_cool_seconds = maxf(float(cannon.get("full_cool_seconds", full_cool_seconds)), 0.001)
	reload_seconds = float(cannon.get("reload_seconds", reload_seconds))
	muzzle_speed_kmh = float(cannon.get("muzzle_speed_kmh", muzzle_speed_kmh))
	bullet_lifetime_seconds = float(cannon.get("bullet_lifetime_seconds", bullet_lifetime_seconds))


func _apply_temperature_model() -> void:
	# Normalized 0..60 internal scale; only the two burst/cool durations are
	# authored in the aircraft JSON.
	heat_capacity = 60.0
	heat_per_shot = heat_capacity / maxf(burst_duration_seconds * maxf(fire_rate_per_second, 0.001), 0.001)
	cooling_per_second = heat_capacity / full_cool_seconds
	heat = clampf(heat, 0.0, heat_capacity)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.is_action_pressed("reload"):
		if request_manual_reload():
			get_viewport().set_input_as_handled()


func _is_key(event: InputEventKey, keycode: int) -> bool:
	return event.keycode == keycode or event.physical_keycode == keycode


func _is_cannon_selected() -> bool:
	return _weapon_state != null and is_instance_valid(_weapon_state) and bool(_weapon_state.call("is_cannon_selected"))


func _physics_process(delta: float) -> void:
	if _player == null or _enemy == null:
		return
	if not bool(_player.get("alive")):
		_shot_timer = 0.0
		_update_bullets(delta)
		queue_redraw()
		return
	# A reload is a fixed 10 s lockout; heat cooling continues in the background.
	if reload_remaining > 0.0:
		reload_remaining = maxf(0.0, reload_remaining - delta)
		if reload_remaining <= 0.0:
			reload_remaining = 0.0
			ammo = max_ammo
			# Global cannon rule: every reload completion (manual, empty or
			# overheat) leaves the weapon at zero heat. Future AI cannon logic
			# must share this rule rather than only cooling naturally.
			heat = 0.0
			_shot_timer = 0.0
			reload_finished.emit()
	var manual_control := not bool(_player.get("ai_controlled"))
	var manual_wants_fire := manual_control and _is_cannon_selected() and (Input.is_action_pressed("fire") or TouchInputState.fire_held)
	var wants_fire := manual_wants_fire or ai_fire_requested
	var burst_ready := wants_fire and reload_remaining <= 0.0 and ammo > 0 and heat < heat_capacity - HEAT_EPSILON
	if burst_ready:
		if _shot_timer > 0.0:
			_shot_timer = maxf(0.0, _shot_timer - delta)
		# Small epsilon: repeated 1/60 s subtractions of 1/12 s can leave a
		# positive rounding remainder (~1e-17); without this the cannon would
		# only fire every 6th tick (10/s) instead of every 5th (12/s).
		if _shot_timer <= FIRE_TIMER_EPSILON:
			fire_one_shot()
			_shot_timer = 0.0 if reload_remaining > 0.0 else 1.0 / maxf(fire_rate_per_second, 0.001)
		# A burst frame (even between two shot ticks) never cools heat.
	else:
		_shot_timer = 0.0
		if heat > 0.0:
			heat = maxf(0.0, heat - cooling_per_second * delta)
	_update_bullets(delta)
	queue_redraw()


## Fires one cannon round immediately. Public so the firing/reload logic can be
## exercised deterministically; normal gameplay calls it from the rate loop.
func fire_one_shot() -> bool:
	if reload_remaining > 0.0 or ammo <= 0 or heat >= heat_capacity - HEAT_EPSILON:
		return false
	ammo -= 1
	heat = minf(heat_capacity, heat + heat_per_shot)
	_spawn_bullet()
	cannon_fired.emit()
	if ammo <= 0 or heat >= heat_capacity - HEAT_EPSILON:
		ammo = maxi(ammo, 0)
		_begin_reload("empty" if ammo <= 0 else "overheat")
	return true


func _spawn_bullet() -> void:
	var forward := Vector2.UP.rotated(_player.global_rotation)
	var carrier_velocity := Vector2.ZERO
	if _player.has_method("get_velocity_vector_kmh"):
		carrier_velocity = _player.call("get_velocity_vector_kmh")
	var velocity_kmh: Vector2 = carrier_velocity + forward * muzzle_speed_kmh
	_bullets.append({
		"position": _player.global_position,
		"velocity": velocity_kmh * KMH_TO_WORLD_PX_S,
		"age": 0.0,
		"lifetime": bullet_lifetime_seconds,
	})


func _begin_reload(reason: String) -> bool:
	if reload_remaining > 0.0:
		return false
	reload_remaining = reload_seconds
	_shot_timer = 0.0
	reload_started.emit(reason)
	return true


func _try_start_manual_reload() -> bool:
	# R is only accepted when the magazine is not full and no reload is active.
	if reload_remaining > 0.0 or ammo >= max_ammo:
		return false
	return _begin_reload("manual")


func request_manual_reload() -> bool:
	## Shared entry point for the reload key and the touch RELOAD button.
	return _try_start_manual_reload()


func set_ai_fire_requested(requested: bool) -> void:
	ai_fire_requested = requested


func get_heat_fraction() -> float:
	return clampf(heat / maxf(heat_capacity, 0.001), 0.0, 1.0)


func next_shot_would_overheat() -> bool:
	return heat + heat_per_shot >= heat_capacity - HEAT_EPSILON


func is_reloading() -> bool:
	return reload_remaining > 0.0


func get_ammo() -> int:
	return ammo


func _update_bullets(delta: float) -> void:
	if _bullets.is_empty():
		return
	var enemy_alive := bool(_enemy.get("alive"))
	var enemy_position: Vector2 = _enemy.global_position
	var kept: Array[Dictionary] = []
	for bullet in _bullets:
		var start: Vector2 = bullet["position"]
		var velocity: Vector2 = bullet["velocity"]
		var end := start + velocity * delta
		var age := float(bullet["age"]) + delta
		var hit := false
		if enemy_alive:
			var closest := Geometry2D.get_closest_point_to_segment(enemy_position, start, end)
			var fuse_radius_world_px := GameUnits.km_to_world_pixels(GameConfig.CANNON_PROXIMITY_FUSE_KM)
			if closest.distance_squared_to(enemy_position) <= fuse_radius_world_px * fuse_radius_world_px:
				hit = true
				if _enemy.has_method("apply_cannon_hit"):
					_enemy.call("apply_cannon_hit")
					enemy_alive = bool(_enemy.get("alive"))
					cannon_hit_aircraft.emit(_enemy.global_position)
				elif _enemy.has_method("take_hit"):
					_enemy.call("take_hit")
					enemy_alive = bool(_enemy.get("alive"))
					cannon_hit_aircraft.emit(_enemy.global_position)
		if hit or age >= float(bullet["lifetime"]):
			continue
		bullet["position"] = end
		bullet["age"] = age
		kept.append(bullet)
	_bullets = kept


func _draw() -> void:
	for bullet in _bullets:
		var position: Vector2 = bullet["position"]
		var velocity: Vector2 = bullet["velocity"]
		if velocity.is_zero_approx():
			continue
		var direction := velocity.normalized()
		# White tracer: one world pixel wide, four world pixels long.
		draw_line(position - direction * 4.0, position, GamePalette.WHITE, 1.0, false)


func get_cannon_state() -> Dictionary:
	return {
		"ammo": ammo,
		"max_ammo": max_ammo,
		"heat": heat,
		"heat_capacity": heat_capacity,
		"reload_remaining": reload_remaining,
		"reloading": reload_remaining > 0.0,
		"selected": _is_cannon_selected(),
		"bullet_count": _bullets.size(),
	}


func get_bullet_count() -> int:
	return _bullets.size()


func clear_bullets() -> void:
	_bullets.clear()
	queue_redraw()
