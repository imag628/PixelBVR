extends Node2D

## Enemy automatic cannon. Uses the enemy aircraft's cannon JSON block and the
## same rate/heat/reload/proximity rules as the player's gun. AI only requests
## trigger intent; this node still enforces fire rate, reload and cooling.
## Reload completion always restores ammo and heat=0 (global cannon rule).

signal cannon_fired
signal cannon_hit_player(hit_position: Vector2)

@export var enemy_path: NodePath
@export var player_path: NodePath

const HEAT_EPSILON := 0.0001
const FIRE_TIMER_EPSILON := 0.00001
const DISTANCE_EPSILON := 0.0001

var fire_rate_per_second: float = 5.0
var max_ammo: int = 60
var burst_duration_seconds: float = 2.0
var full_cool_seconds: float = 3.0
var reload_seconds: float = 10.0
var muzzle_speed_kmh: float = 3000.0
var bullet_lifetime_seconds: float = 3.5
var damage_per_hit: float = 15.0
var heat_capacity: float = 60.0
var heat_per_shot: float = 2.5
var cooling_per_second: float = 20.0
var ammo: int = 100
var heat: float = 0.0
var reload_remaining: float = 0.0
var ai_fire_requested: bool = false

var _enemy: Node2D
var _player: Node2D
var _shot_timer: float = 0.0
var _bullets: Array[Dictionary] = []
var _battle_audio: Node


func _ready() -> void:
	_enemy = get_node_or_null(enemy_path) as Node2D
	_player = get_node_or_null(player_path) as Node2D
	if _enemy == null or _player == null:
		push_warning("EnemyCannonManager: missing enemy or player node")
		return
	var aircraft_id := str(_enemy.get("aircraft_id"))
	if aircraft_id.is_empty():
		aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	var aircraft := GameConfig.get_aircraft(aircraft_id)
	var cannon: Dictionary = aircraft.get("cannon", {})
	fire_rate_per_second = maxf(float(cannon.get("fire_rate_per_second", fire_rate_per_second)), 0.001)
	max_ammo = maxi(int(cannon.get("max_ammo", max_ammo)), 0)
	burst_duration_seconds = maxf(float(cannon.get("burst_duration_seconds", burst_duration_seconds)), 0.001)
	full_cool_seconds = maxf(float(cannon.get("full_cool_seconds", full_cool_seconds)), 0.001)
	reload_seconds = maxf(float(cannon.get("reload_seconds", reload_seconds)), 0.0)
	muzzle_speed_kmh = maxf(float(cannon.get("muzzle_speed_kmh", muzzle_speed_kmh)), 1.0)
	bullet_lifetime_seconds = maxf(float(cannon.get("bullet_lifetime_seconds", bullet_lifetime_seconds)), 0.001)
	damage_per_hit = maxf(float(cannon.get("damage_per_hit", damage_per_hit)), 0.0)
	heat_capacity = 60.0
	heat_per_shot = heat_capacity / (burst_duration_seconds * fire_rate_per_second)
	cooling_per_second = heat_capacity / full_cool_seconds
	ammo = max_ammo
	heat = 0.0
	reload_remaining = 0.0
	_battle_audio = get_tree().current_scene.get_node_or_null("BattleAudio") if get_tree().current_scene != null else null


func set_ai_fire_requested(requested: bool) -> void:
	ai_fire_requested = requested


func request_manual_reload() -> bool:
	if reload_remaining > 0.0 or ammo >= max_ammo:
		return false
	return _begin_reload()


func get_heat_fraction() -> float:
	return clampf(heat / maxf(heat_capacity, 0.001), 0.0, 1.0)


func next_shot_would_overheat() -> bool:
	return heat + heat_per_shot >= heat_capacity - HEAT_EPSILON


func is_reloading() -> bool:
	return reload_remaining > 0.0


func get_ammo() -> int:
	return ammo


## HUD compatibility for the shared-world local PvP P2 view. Enemy and player
## cannons use identical state field names; P2 owns an EnemyCannonManager.
func get_cannon_state() -> Dictionary:
	return {
		"ammo": ammo,
		"max_ammo": max_ammo,
		"heat": heat,
		"heat_capacity": heat_capacity,
		"reload_remaining": reload_remaining,
		"reloading": reload_remaining > 0.0,
		"selected": false,
		"bullet_count": _bullets.size(),
	}


func _physics_process(delta: float) -> void:
	if _enemy == null or _player == null:
		return
	if not bool(_enemy.get("alive")):
		_shot_timer = 0.0
		_update_bullets(delta)
		queue_redraw()
		return
	if reload_remaining > 0.0:
		reload_remaining = maxf(0.0, reload_remaining - delta)
		if reload_remaining <= 0.0:
			reload_remaining = 0.0
			ammo = max_ammo
			# Global cannon rule: every reload completion resets heat to zero.
			heat = 0.0
			_shot_timer = 0.0
	var can_fire := (
		ai_fire_requested
		and reload_remaining <= 0.0
		and ammo > 0
		and heat < heat_capacity - HEAT_EPSILON
	)
	if can_fire:
		if _shot_timer > 0.0:
			_shot_timer = maxf(0.0, _shot_timer - delta)
		if _shot_timer <= FIRE_TIMER_EPSILON:
			fire_one_shot()
			_shot_timer = 0.0 if reload_remaining > 0.0 else 1.0 / fire_rate_per_second
	else:
		_shot_timer = 0.0
		if heat > 0.0:
			heat = maxf(0.0, heat - cooling_per_second * delta)
	_update_bullets(delta)
	queue_redraw()


func fire_one_shot() -> bool:
	if reload_remaining > 0.0 or ammo <= 0 or heat >= heat_capacity - HEAT_EPSILON:
		return false
	ammo -= 1
	heat = minf(heat_capacity, heat + heat_per_shot)
	_spawn_bullet()
	cannon_fired.emit()
	if _battle_audio != null and _battle_audio.has_method("play_enemy_cannon_fire"):
		_battle_audio.call("play_enemy_cannon_fire", _enemy.global_position)
	if ammo <= 0 or heat >= heat_capacity - HEAT_EPSILON:
		ammo = maxi(ammo, 0)
		_begin_reload()
	return true


func _begin_reload() -> bool:
	if reload_remaining > 0.0:
		return false
	reload_remaining = reload_seconds
	_shot_timer = 0.0
	return true


func _spawn_bullet() -> void:
	var forward := Vector2.UP.rotated(_enemy.global_rotation)
	var carrier_velocity := Vector2.ZERO
	if _enemy.has_method("get_velocity_vector_kmh"):
		carrier_velocity = _enemy.call("get_velocity_vector_kmh")
	var velocity_kmh: Vector2 = carrier_velocity + forward * muzzle_speed_kmh
	var velocity_px_s: Vector2 = velocity_kmh * (GameUnits.PIXELS_PER_KM / 3600.0)
	_bullets.append({
		"position": _enemy.global_position,
		"velocity": velocity_px_s,
		"age": 0.0,
		"lifetime": bullet_lifetime_seconds,
	})


func _update_bullets(delta: float) -> void:
	var fuse_radius: float = GameUnits.km_to_world_pixels(GameConfig.CANNON_PROXIMITY_FUSE_KM)
	for i in range(_bullets.size() - 1, -1, -1):
		var bullet: Dictionary = _bullets[i]
		var start: Vector2 = bullet["position"]
		var end: Vector2 = start + Vector2(bullet["velocity"]) * delta
		bullet["age"] = float(bullet["age"]) + delta
		var hit := false
		if bool(_player.get("alive")):
			var closest := Geometry2D.get_closest_point_to_segment(_player.global_position, start, end)
			hit = closest.distance_squared_to(_player.global_position) <= fuse_radius * fuse_radius
		if hit:
			_bullets.remove_at(i)
			_player.call("apply_cannon_hit", damage_per_hit)
			cannon_hit_player.emit(_player.global_position)
			continue
		if float(bullet["age"]) >= float(bullet["lifetime"]) - 0.000001:
			_bullets.remove_at(i)
			continue
		bullet["position"] = end
		_bullets[i] = bullet


func _draw() -> void:
	for bullet in _bullets:
		var pos: Vector2 = bullet["position"]
		var vel: Vector2 = bullet["velocity"]
		# Same white tracer as the player's cannon: one world pixel wide, four
		# world pixels long, no antialiasing.
		draw_line(pos - vel.normalized() * 4.0, pos, GamePalette.WHITE, 1.0, false)


func get_bullet_count() -> int:
	return _bullets.size()
