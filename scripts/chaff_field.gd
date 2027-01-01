extends Node2D

## Shared chaff field for player and AI countermeasures (design section 23).
## - Charges/replenish interval come from each aircraft's countermeasures JSON
##   (reload +1 per interval, capped at max; interval 0 = no refill).
##   0.5 s release cooldown and cloud lifetime/behavior stay global.
## - Each cloud is fixed in the world, grows from 0 km to 0.4 km radius and
##   fades linearly from full strength to zero over its lifetime.
## - Any active-radar missile (ACTIVE_TRACK) whose own seeker range circle
##   intersects a cloud inside its forward +-45 degree tracking sector gets a
##   lock-quality multiplier: one full-strength cloud
##   x0.95, stacking multiplicatively down to a x0.75 floor. Ownership never
##   matters: player and AI chaff affect both sides equally.
## - Player releases with E; AI calls try_deploy_ai() (the same _try_deploy
##   path, charges and cooldown) when its later tactics decide to.

signal chaff_deployed(owner_id: String, world_position: Vector2)

@export var player_path: NodePath
@export var enemy_path: NodePath
@export var max_charges_per_aircraft: int = 20
@export var release_cooldown_seconds: float = 0.5
@export var cloud_lifetime_seconds: float = 4.0
@export var radius_start_km: float = 0.0
@export var radius_end_km: float = 0.4
## A full-strength cloud multiplies the seeker lock-quality factor by (1 - 0.05) = 0.95.
@export_range(0.0, 0.5, 0.01) var strength_per_cloud: float = 0.05
## Multiple clouds stack multiplicatively but never below x0.75.
@export_range(0.0, 1.0, 0.01) var minimum_chaff_factor: float = 0.75
@export var dots_per_cloud: int = 72
@export var dot_size_px: float = 1.0

var _player: Node2D
var _enemy: Node2D
## owner id -> aircraft. Legacy 1v1 uses "player"/"ai"; 5v5 registers each
## wingman/enemy under its unit id (the human keeps the "player" key so the
## existing readout/touch helpers continue to work unchanged).
var _owners: Dictionary = {}
var _remaining: Dictionary = {"player": 20, "ai": 20}
var _max_charges: Dictionary = {"player": 20, "ai": 20}
var _replenish_intervals: Dictionary = {"player": 0.0, "ai": 0.0}
var _replenish_timers: Dictionary = {"player": 0.0, "ai": 0.0}
var _cooldowns: Dictionary = {"player": 0.0, "ai": 0.0}
var _clouds: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _serial: int = 0


func _ready() -> void:
	GameSettings.ensure_actions()
	release_cooldown_seconds = GameConfig.CHAFF_RELEASE_COOLDOWN_SECONDS
	_player = get_node_or_null(player_path) as Node2D
	_enemy = get_node_or_null(enemy_path) as Node2D
	_register_owner("player", _player)
	_register_owner("ai", _enemy)
	_rng.seed = 0xC4AFF
	if _player == null or _enemy == null:
		push_warning("ChaffField: player or enemy node not found")
	queue_redraw()


func _register_owner(owner_id: String, aircraft_node: Node2D) -> void:
	if owner_id.is_empty() or aircraft_node == null or not is_instance_valid(aircraft_node):
		return
	_owners[owner_id] = aircraft_node
	var countermeasures := _countermeasures_for_aircraft(aircraft_node)
	_max_charges[owner_id] = maxi(int(countermeasures.get("chaff_charges", max_charges_per_aircraft)), 0)
	_remaining[owner_id] = int(_max_charges[owner_id])
	_replenish_intervals[owner_id] = maxf(float(countermeasures.get("chaff_replenish_seconds", 0.0)), 0.0)
	_replenish_timers[owner_id] = 0.0
	_cooldowns[owner_id] = 0.0


## 5v5 setup: register each aircraft under a unique owner id. Can be called
## after _ready; the new owner starts at that aircraft's full chaff loadout.
func register_aircraft(owner_id: String, aircraft_node: Node2D) -> void:
	_register_owner(owner_id, aircraft_node)


func try_deploy_owner(owner_id: String) -> bool:
	if not _owners.has(owner_id):
		return false
	var aircraft_node := _owners.get(owner_id) as Node2D
	if aircraft_node == null or not is_instance_valid(aircraft_node) or not bool(aircraft_node.get("alive")):
		return false
	return _try_deploy(owner_id, aircraft_node.global_position)


func _countermeasures_for_aircraft(aircraft_node: Node2D) -> Dictionary:
	if aircraft_node == null or not is_instance_valid(aircraft_node):
		return {}
	var aircraft_id := str(aircraft_node.get("aircraft_id"))
	if aircraft_id.is_empty():
		aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	var aircraft := GameConfig.get_aircraft(aircraft_id)
	var countermeasures: Dictionary = aircraft.get("countermeasures", {})
	return countermeasures


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventKey and event.pressed and not event.echo and _is_release_key(event):
		if try_deploy_player():
			get_viewport().set_input_as_handled()


func _is_release_key(event: InputEventKey) -> bool:
	return event.is_action_pressed("chaff")


func try_deploy_player() -> bool:
	if _player == null or not is_instance_valid(_player) or not bool(_player.get("alive")):
		return false
	return _try_deploy("player", _player.global_position)


## Entry point for the future enemy AI. Uses the same charges, cooldown,
## cloud lifetime/radius/strength and world-space field as the player.
func try_deploy_ai() -> bool:
	if _enemy == null or not is_instance_valid(_enemy) or not bool(_enemy.get("alive")):
		return false
	return _try_deploy("ai", _enemy.global_position)


func _try_deploy(owner_id: String, world_position: Vector2) -> bool:
	if not _remaining.has(owner_id):
		return false
	if int(_remaining[owner_id]) <= 0 or float(_cooldowns[owner_id]) > 0.000001:
		return false
	_remaining[owner_id] = int(_remaining[owner_id]) - 1
	_cooldowns[owner_id] = release_cooldown_seconds
	_clouds.append(_make_cloud(owner_id, world_position))
	_serial += 1
	chaff_deployed.emit(owner_id, world_position)
	queue_redraw()
	return true


func _make_cloud(owner_id: String, world_position: Vector2) -> Dictionary:
	var dots: Array[Vector2] = []
	var flicker_phases: Array[float] = []
	var flicker_rates: Array[float] = []
	var flicker_shades: Array[float] = []
	for i in range(dots_per_cloud):
		var angle := _rng.randf_range(0.0, TAU)
		var distance := sqrt(_rng.randf())
		dots.append(Vector2(cos(angle), sin(angle)) * distance)
		flicker_phases.append(_rng.randf_range(0.0, TAU))
		flicker_rates.append(_rng.randf_range(6.0, 18.0))
		flicker_shades.append(_rng.randf_range(0.55, 1.0))
	return {
		"owner": owner_id,
		"position": world_position,
		"age": 0.0,
		"lifetime": cloud_lifetime_seconds,
		"dots": dots,
		"flicker_phases": flicker_phases,
		"flicker_rates": flicker_rates,
		"flicker_shades": flicker_shades,
		"serial": _serial,
	}


func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	for owner_id in _cooldowns.keys():
		_cooldowns[owner_id] = maxf(0.0, float(_cooldowns[owner_id]) - delta)
		if float(_cooldowns[owner_id]) < 0.000001:
			_cooldowns[owner_id] = 0.0
	_update_chaff_replenishment(delta)
	if _clouds.is_empty():
		return
	for i in range(_clouds.size() - 1, -1, -1):
		var cloud: Dictionary = _clouds[i]
		cloud["age"] = float(cloud["age"]) + delta
		if float(cloud["age"]) >= float(cloud["lifetime"]) - 0.000001:
			_clouds.remove_at(i)
		else:
			_clouds[i] = cloud
	queue_redraw()


func get_remaining_charges(owner_id: String = "player") -> int:
	return int(_remaining.get(owner_id, 0))


func get_cooldown_remaining(owner_id: String = "player") -> float:
	return float(_cooldowns.get(owner_id, 0.0))


func _update_chaff_replenishment(delta: float) -> void:
	for owner_id in _owners.keys():
		var interval := float(_replenish_intervals.get(owner_id, 0.0))
		if interval <= 0.0:
			_replenish_timers[owner_id] = 0.0
			continue
		var aircraft_node := _owners.get(owner_id) as Node2D
		if aircraft_node == null or not is_instance_valid(aircraft_node) or not bool(aircraft_node.get("alive")):
			continue
		var timer := float(_replenish_timers.get(owner_id, 0.0)) + delta
		var max_count := int(_max_charges.get(owner_id, 0))
		while timer + 0.000001 >= interval:
			timer = maxf(0.0, timer - interval)
			var current := int(_remaining.get(owner_id, 0))
			if current < max_count:
				_remaining[owner_id] = current + 1
		_replenish_timers[owner_id] = timer


func get_max_charges(owner_id: String = "player") -> int:
	return int(_max_charges.get(owner_id, 0))


func get_replenish_interval_seconds(owner_id: String = "player") -> float:
	return float(_replenish_intervals.get(owner_id, 0.0))


## Seconds until the next automatic +1 attempt. Returns 0 when replenishment is
## disabled (configured interval 0).
func get_replenish_time_remaining(owner_id: String = "player") -> float:
	var interval := float(_replenish_intervals.get(owner_id, 0.0))
	if interval <= 0.0:
		return 0.0
	return maxf(0.0, interval - float(_replenish_timers.get(owner_id, 0.0)))


func get_cloud_count() -> int:
	return _clouds.size()


func get_clouds() -> Array[Dictionary]:
	return _clouds


func _cloud_radius_km(cloud: Dictionary) -> float:
	var lifetime := maxf(float(cloud.get("lifetime", cloud_lifetime_seconds)), 0.001)
	var t := clampf(float(cloud.get("age", 0.0)) / lifetime, 0.0, 1.0)
	return lerpf(radius_start_km, radius_end_km, t)


func _cloud_weight(cloud: Dictionary) -> float:
	var lifetime := maxf(float(cloud.get("lifetime", cloud_lifetime_seconds)), 0.001)
	return clampf(1.0 - float(cloud.get("age", 0.0)) / lifetime, 0.0, 1.0)


## Combined chaff multiplier for an active-radar missile at `missile_position`.
## A cloud counts only when it lies inside the missile's forward tracking
## sector (within `tracking_half_angle_deg`, default +-45 degrees) and its disc
## intersects the seeker range circle (distance <= radar range + cloud radius).
## Ownership is ignored. Returns 1.0 when no chaff is in the sector.
func get_chaff_factor(missile_position: Vector2, radar_range_km: float, missile_forward: Vector2, tracking_half_angle_deg: float = 45.0) -> float:
	var factor := 1.0
	var forward := missile_forward.normalized() if not missile_forward.is_zero_approx() else Vector2.UP
	var half_angle_rad := deg_to_rad(tracking_half_angle_deg)
	for cloud in _clouds:
		var radius_world := GameUnits.km_to_world_pixels(radar_range_km + _cloud_radius_km(cloud))
		var to_cloud: Vector2 = cloud["position"] - missile_position
		if to_cloud.length() > radius_world:
			continue
		if not to_cloud.is_zero_approx() and absf(wrapf(forward.angle_to(to_cloud), -PI, PI)) > half_angle_rad + 0.0001:
			continue
		factor *= (1.0 - strength_per_cloud * _cloud_weight(cloud))
	return clampf(factor, minimum_chaff_factor, 1.0)


## New-radar chaff rule: count every cloud whose disc touches the +-7.5 degree
## corridor around the line from the observer to the target. There is no
## distance limit; a disc edge grazing the corridor counts, and an observer
## inside a cloud counts every direction as covered. Ownership is ignored.
func get_target_chaff_factor(observer_position: Vector2, target_position: Vector2) -> float:
	var to_target := target_position - observer_position
	if to_target.is_zero_approx():
		return 1.0
	var target_direction := to_target.normalized()
	var half_angle := deg_to_rad(7.5)
	var factor := 1.0
	for cloud in _clouds:
		var radius_world := GameUnits.km_to_world_pixels(_cloud_radius_km(cloud))
		var to_cloud: Vector2 = cloud["position"] - observer_position
		var cloud_distance := to_cloud.length()
		if cloud_distance <= radius_world + 0.0001:
			# Observer is inside (or touching) the cloud: all directions covered.
			factor *= (1.0 - strength_per_cloud * _cloud_weight(cloud))
			continue
		var angular_radius := asin(clampf(radius_world / cloud_distance, 0.0, 1.0))
		var angular_distance := absf(wrapf(target_direction.angle_to(to_cloud), -PI, PI))
		if angular_distance <= half_angle + angular_radius + 0.0001:
			factor *= (1.0 - strength_per_cloud * _cloud_weight(cloud))
	return clampf(factor, minimum_chaff_factor, 1.0)


func _draw() -> void:
	if _clouds.is_empty():
		return
	for cloud in _clouds:
		var lifetime := maxf(float(cloud.get("lifetime", cloud_lifetime_seconds)), 0.001)
		var t := clampf(float(cloud.get("age", 0.0)) / lifetime, 0.0, 1.0)
		var radius_world := GameUnits.km_to_world_pixels(lerpf(radius_start_km, radius_end_km, t))
		var alpha := clampf(1.0 - t, 0.0, 1.0)
		if alpha <= 0.0:
			continue
		var dots: Array = cloud.get("dots", [])
		var phases: Array = cloud.get("flicker_phases", [])
		var rates: Array = cloud.get("flicker_rates", [])
		var shades: Array = cloud.get("flicker_shades", [])
		var age := float(cloud.get("age", 0.0))
		for index in range(dots.size()):
			var dot: Vector2 = dots[index]
			var world_dot: Vector2 = cloud["position"] + dot * radius_world
			var wave := 0.0
			var shade := 0.8
			if index < phases.size() and index < rates.size() and index < shades.size():
				wave = sin(age * float(rates[index]) + float(phases[index]))
				shade = float(shades[index])
			# Each particle twinkles independently: at wave troughs it is off,
			# otherwise its brightness varies with its own random rate/phase.
			if wave < -0.25:
				continue
			var glint := clampf((wave + 0.25) / 1.25, 0.0, 1.0)
			var flicker_alpha := alpha * (0.35 + 0.65 * glint)
			draw_rect(Rect2(world_dot, Vector2(dot_size_px, dot_size_px)), Color(shade, shade, shade, flicker_alpha))
