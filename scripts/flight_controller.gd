extends Node2D

signal destroyed(world_position: Vector2)
## Emitted for every real enemy-cannon hit, including the fifth lethal hit.
signal cannon_hit_taken(hit_position: Vector2)

## Point-mass aircraft controller: throttle, afterburner, aerodynamic drag
## (including optional supersonic wave drag), 9G turn model and binary key
## control with a rate-limited steering input.
## The node origin is the only gameplay point; the Visual child is decoupled.
##
## Values below are the empty-aircraft calibration for this airframe. Different
## aircraft can be separate scenes/instances with their own exported values.

@export_group("Start state")
@export_range(0.0, 100.0, 0.5) var throttle_percent: float = 90.0
@export_range(0.0, 2000.0, 0.1) var speed_kmh: float = 700.0
@export var afterburner: bool = false
@export_range(0, 100, 1) var missile_count: int = 0
## Which entry in res://config/aircraft.json this node loads.
@export var aircraft_id: String = "f35a_current"

@export_group("Empty-aircraft envelope")
## Full-afterburner acceleration at v=0 (km/h per second). Calibrated so that
## full AB, straight and empty goes 600 -> 1000 km/h in 12.0 seconds.
@export var empty_ab_acceleration_kmh_s: float = 47.63375
@export var dry_top_speed_kmh: float = 1100.0
@export var ab_top_speed_kmh: float = 1500.0
@export var max_g: float = 9.0
## Speed at which the lift limit reaches max_g. Below it the available lift
## load factor falls with speed squared; above it the structural max_g applies.
@export var lift_corner_speed_kmh: float = 606.8

@export_group("Loadout")
@export var max_missile_count: int = 6
@export_range(0.0, 1.0, 0.01) var full_load_mass_increase: float = 0.10
## Full-load AB top speed after adding store drag; 1400 km/h for this aircraft.
@export var full_load_ab_top_speed_kmh: float = 1400.0
## C: at full actual load (load_ratio = current_g/max_g = 1) turning adds this
## multiple of the current drag. Tuned so a clean aircraft at full afterburner
## and full rudder settles at about 800 km/h:
## C = (straight AB top speed / 800)^2 - 1 = (1500/800)^2 - 1.
@export var full_turn_extra_drag: float = 2.515625

@export_group("RCS")
## Dimensionless RCS/tracking-quality factor used by the multi-target radar.
## 1.0 is the baseline; higher is easier to track, lower is harder to track.
@export_range(0.05, 5.0, 0.01) var rcs: float = 1.0

@export_group("Controls")
## Steering input travels at this fraction per second: -1 to +1 takes 1 s,
## -1 to 0 (or 0 to +1) takes 0.5 s.
@export var steer_rate_per_s: float = 2.0
## Maximum angular-rate guard, separate from the stall authority below.
@export var low_speed_turn_rate_cap_deg_s: float = 30.0
## Temporary debug helper for testing loadout feel: number keys 0..4 and 6 set
## the missile count directly. Key 5 is reserved for enemy missile debugging.
## Remove when real loadout selection is implemented.
@export var debug_loadout_hotkeys: bool = true

@export_group("AI")
## Used when this aircraft is driven by an AIController (either side can be AI).
@export_range(0, 3, 1) var ai_difficulty_index: int = 1
## 0 = randomize per run; non-zero gives deterministic AI draws.
@export var ai_seed: int = 0
## Debug RADAR TEST only: > 0 holds this aircraft on a straight course at the
## given speed with no throttle/steering/AI input. Zero keeps normal flight.
@export var straight_cruise_speed_kmh: float = 0.0

@export_group("Stall")
## Deep-stall threshold: below this speed lift capability collapses steeply.
## The old linear stall-authority mechanism has been removed.
@export var deep_stall_speed_kmh: float = 280.0

@export_group("Supersonic wave drag")
## Above GameConfig.SUPERSONIC_DRAG_START_KMH the air drag is multiplied by
## 1 + wave_drag_coeff * ((v / 1250)^2 - 1).
## Zero restores the legacy pure-quadratic drag model.
@export var wave_drag_coeff: float = 0.0

@export_group("Aircraft trail particles")
@export var particle_field_path: NodePath
## Trail emission density at 100% throttle (particles/s). Below 100% it
## scales linearly with throttle; afterburner uses 1.5x this value.
@export var afterburner_trail_rate: float = 15.0

var steer: float = 0.0
## AI input interface. The player leaves ai_controlled=false and uses the
## existing keyboard actions. An AI sets these intents and still goes through
## the same rate-limited steering/throttle model.
var ai_controlled: bool = false
## LAN client-side prediction: a client runs only its own flight integration
## and trail. Authoritative death, boundary/deep-stall countdowns, radar lock
## and damage stay on the host and arrive in snapshots.
var network_prediction_enabled: bool = false
var ai_steer_input: float = 0.0
var ai_throttle_target: float = 0.0
var ai_afterburner_requested: bool = false
## Touch steering target: world direction in radians, with y down matching
## screen/world coordinates (0 = east/right, -PI/2 = north/up).
## MatchController sets it from a press/drag in the battle area.
var touch_heading_active: bool = false
var touch_target_heading_rad: float = 0.0
## Shared nose-radar lock state for any aircraft (player or AI side).
var radar_locked: bool = false
## Missile tracker interface: 1 while locked, 0 otherwise.
var state: int = 0
var target_in_cone: bool = false
var ai_controller: Node
@export_group("Touch steering")
## Heading error at which steering reaches full authority while turning.
@export var touch_full_turn_error_deg: float = 16.0
@export var touch_heading_deadband_deg: float = 0.5
## Current lateral load in g; consumed by the screen-space G-load HUD.
var current_g: float = 0.0
## Target-validity flag used by missiles and hit handling. Once false all
## later damage is ignored and the death sequence is already running.
var alive: bool = true
## Squad identity. Empty in legacy 1v1; 5 VS 5 sets "blue"/"red" and a unit id
## such as "blue_1"/"red_3". Weapons use these to filter friendly targets.
var team_id: String = ""
var unit_id: String = ""
var callsign: String = ""
## Kill-credit metadata captured by the final lethal hit. Self-destruction
## (boundary/deep stall) leaves both empty.
var last_killer_unit_id: String = ""
var last_killer_aircraft_id: String = ""
## Danger countdown state, read by BoundaryWarningHud. Inside the band this
## counts down; outside it resets to the global boundary limit (5 s).
var in_boundary_zone: bool = false
var boundary_time_remaining: float = 5.0
## Deep-stall state used by StallWarning, UiShake and future AI safety logic.
var deep_stalled: bool = false
var deep_stall_time_remaining: float = 5.0

var _was_throttle_up_pressed: bool = false
var _particle_field: Node
var _particle_accumulator: float = 0.0
var _visual_root: Node2D
var _deep_stall_recovery_timer: float = 0.0
var _deep_stall_shake_time: float = 0.0
## Hidden airframe hit points loaded from the aircraft JSON defense block.
## Cannon damage accumulates for the whole battle; it never auto-recovers.
var _max_hit_points: float = 100.0
var _hit_points_remaining: float = 100.0
var _radar_target: Node2D
var _radar_outside_timer: float = 0.0
var _radar_last_known_position: Vector2 = Vector2.ZERO
var _radar_last_known_velocity_kmh: Vector2 = Vector2.ZERO
const GRAVITY_MPS2 := 9.80665
const AFTERBURNER_TRAIL_MULTIPLIER := 1.5
const DEBUG_LOADOUT_KEYS := [KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]


func _ready() -> void:
	_apply_aircraft_config()
	throttle_percent = clampf(throttle_percent, 0.0, 100.0)
	speed_kmh = maxf(speed_kmh, 0.0)
	# Every match starts at the selected aircraft's full configured loadout.
	missile_count = maxi(max_missile_count, 0)
	if afterburner:
		throttle_percent = 100.0
	boundary_time_remaining = GameConfig.BOUNDARY_LIMIT_SECONDS
	in_boundary_zone = false
	_hit_points_remaining = _max_hit_points
	_particle_field = get_node_or_null(particle_field_path)
	_visual_root = get_node_or_null("Visual") as Node2D
	deep_stalled = false
	deep_stall_time_remaining = GameConfig.DEEP_STALL_TIME_LIMIT_SECONDS
	_deep_stall_recovery_timer = 0.0
	_deep_stall_shake_time = 0.0
	if _visual_root != null:
		_visual_root.rotation = 0.0


func _apply_aircraft_config() -> void:
	var aircraft := GameConfig.get_aircraft(aircraft_id)
	if aircraft.is_empty():
		push_warning("FlightController: aircraft config '%s' not found" % aircraft_id)
		return
	var flight: Dictionary = aircraft.get("flight", {})
	empty_ab_acceleration_kmh_s = float(flight.get("empty_ab_acceleration_kmh_s", empty_ab_acceleration_kmh_s))
	dry_top_speed_kmh = float(flight.get("dry_top_speed_kmh", dry_top_speed_kmh))
	ab_top_speed_kmh = float(flight.get("ab_top_speed_kmh", ab_top_speed_kmh))
	wave_drag_coeff = maxf(float(flight.get("wave_drag_coeff", wave_drag_coeff)), 0.0)
	max_g = float(flight.get("max_g", max_g))
	lift_corner_speed_kmh = maxf(float(flight.get("lift_corner_speed_kmh", lift_corner_speed_kmh)), 1.0)
	low_speed_turn_rate_cap_deg_s = float(flight.get("low_speed_turn_rate_cap_deg_s", low_speed_turn_rate_cap_deg_s))
	full_turn_extra_drag = float(flight.get("full_turn_extra_drag", full_turn_extra_drag))
	deep_stall_speed_kmh = maxf(float(flight.get("deep_stall_speed_kmh", deep_stall_speed_kmh)), 1.0)
	steer_rate_per_s = float(flight.get("steer_rate_per_s", steer_rate_per_s))
	var loadout: Dictionary = aircraft.get("loadout", {})
	max_missile_count = int(loadout.get("max_missile_count", max_missile_count))
	full_load_mass_increase = float(loadout.get("full_load_mass_increase", full_load_mass_increase))
	full_load_ab_top_speed_kmh = float(loadout.get("full_load_ab_top_speed_kmh", full_load_ab_top_speed_kmh))
	var defense: Dictionary = aircraft.get("defense", {})
	_max_hit_points = maxf(float(defense.get("hit_points", _max_hit_points)), 1.0)
	_hit_points_remaining = _max_hit_points
	rcs = clampf(float(aircraft.get("rcs", 1.0)), 0.05, 5.0)
	var visual: Dictionary = aircraft.get("visual", {})
	afterburner_trail_rate = float(visual.get("afterburner_trail_rate", afterburner_trail_rate))
	_apply_aircraft_visual(visual)
	var radar := get_node_or_null("Radar")
	if radar != null and radar.has_method("apply_config"):
		radar.call("apply_config", aircraft.get("radar", {}))
func _apply_aircraft_visual(visual: Dictionary) -> void:
	var body := get_node_or_null("Visual/Body") as Sprite2D
	if body != null:
		var body_path := str(visual.get("aircraft_sprite", ""))
		if not body_path.is_empty() and ResourceLoader.exists(body_path):
			var texture := load(body_path) as Texture2D
			if texture != null:
				body.texture = texture


func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	if straight_cruise_speed_kmh > 0.0:
		_cruise_physics(delta)
		return
	if ai_controlled and ai_controller != null and is_instance_valid(ai_controller):
		ai_controller.call("tick", delta)
	if not network_prediction_enabled:
		_update_debug_loadout()
	_update_throttle(delta)
	_update_steering(delta)
	_update_heading(delta)
	_update_speed(delta)
	_update_position(delta)
	if network_prediction_enabled:
		_update_aircraft_trail(delta)
		return
	_update_deep_stall(delta)
	_update_boundary_danger(delta)
	_update_aircraft_trail(delta)
	_update_radar_lock(delta)


func _cruise_physics(delta: float) -> void:
	# RADAR TEST dummy target: fixed heading and true 700 km/h cruise. Keep the
	# radar state live and draw the normal trail, but do not run flight input,
	# AI, boundary death or loadout hotkeys.
	throttle_percent = 90.0
	afterburner = false
	steer = 0.0
	ai_steer_input = 0.0
	speed_kmh = straight_cruise_speed_kmh
	current_g = 0.0
	deep_stalled = false
	_deep_stall_recovery_timer = 0.0
	_deep_stall_shake_time = 0.0
	if _visual_root != null:
		_visual_root.rotation = 0.0
	_update_position(delta)
	_update_aircraft_trail(delta)
	_update_radar_lock(delta)


func _update_throttle(delta: float) -> void:
	if ai_controlled:
		_update_throttle_ai(delta)
		return
	# Existing project actions already map W/Up and S/Down (plus their WASD and
	# arrow counterparts). Input stays independent from the steering keys.
	var up := Input.is_action_pressed("move_up") or TouchInputState.throttle_up
	var down := Input.is_action_pressed("move_down") or TouchInputState.throttle_down
	var up_just_pressed := up and not _was_throttle_up_pressed

	if afterburner:
		if down:
			# First press pulls the lever back to the 100% dry detent only.
			afterburner = false
			throttle_percent = 100.0
		_was_throttle_up_pressed = up
		return

	if up_just_pressed and not down and throttle_percent >= 99.999:
		# A fresh push at the 100% dry detent lights the single full-AB position.
		afterburner = true
		throttle_percent = 100.0
	elif up and not down:
		throttle_percent = minf(100.0, throttle_percent + GameConfig.THROTTLE_RATE_PERCENT_PER_SECOND * delta)
	elif down and not up:
		throttle_percent = maxf(0.0, throttle_percent - GameConfig.THROTTLE_RATE_PERCENT_PER_SECOND * delta)

	_was_throttle_up_pressed = up


func _update_throttle_ai(delta: float) -> void:
	var rate := GameConfig.THROTTLE_RATE_PERCENT_PER_SECOND
	var target := clampf(ai_throttle_target, 0.0, 100.0)
	if ai_afterburner_requested:
		if afterburner:
			throttle_percent = 100.0
			return
		if throttle_percent < 100.0:
			throttle_percent = minf(100.0, throttle_percent + rate * delta)
			if throttle_percent >= 100.0 - 0.00001:
				throttle_percent = 100.0
				afterburner = true
			return
		throttle_percent = 100.0
		afterburner = true
		return
	if afterburner:
		# Leaving afterburner drops to the 100% dry detent first, matching the
		# player's first S press; further reduction continues at the same rate.
		afterburner = false
		throttle_percent = 100.0
	throttle_percent = move_toward(throttle_percent, target, rate * delta)


func set_ai_control(steer_input: float, throttle_target: float, afterburner_requested: bool) -> void:
	ai_steer_input = clampf(steer_input, -1.0, 1.0)
	ai_throttle_target = clampf(throttle_target, 0.0, 100.0)
	ai_afterburner_requested = afterburner_requested


func set_radar_target(target_node: Node2D) -> void:
	_radar_target = target_node


func attach_ai_controller(options: Dictionary = {}, controller_name: String = "AIController") -> Node:
	## Both sides can be driven by the same AI controller. Side-specific nodes are
	## injected through options; an empty options dictionary keeps the legacy
	## right-side test setup (Enemy missile/cannon managers).
	if ai_controller != null and is_instance_valid(ai_controller):
		return ai_controller
	if _radar_target == null:
		push_warning("FlightController.attach_ai_controller: no radar target set")
		return null
	var ai_script = load("res://scripts/enemy_ai.gd")
	if ai_script == null:
		return null
	ai_controller = ai_script.new()
	ai_controller.name = controller_name
	add_child(ai_controller)
	ai_controlled = true
	debug_loadout_hotkeys = false
	ai_controller.call("setup", self, _radar_target, options)
	return ai_controller


func _update_radar_lock(delta: float) -> void:
	var radar := get_node_or_null("Radar")
	if not alive or _radar_target == null or not is_instance_valid(_radar_target) or radar == null or not bool(_radar_target.get("alive")):
		radar_locked = false
		state = 0
		target_in_cone = false
		_radar_outside_timer = 0.0
		return
	var inside := bool(radar.call("is_point_in_search_cone", _radar_target.global_position))
	target_in_cone = inside
	if inside:
		radar_locked = true
		state = 1
		_radar_outside_timer = 0.0
		_radar_last_known_position = _radar_target.global_position
		_radar_last_known_velocity_kmh = _radar_target_velocity_kmh()
	elif radar_locked:
		_radar_outside_timer += delta
		if _radar_outside_timer >= GameConfig.RADAR_LOCK_TOLERANCE_SECONDS:
			radar_locked = false
			state = 0
			_radar_outside_timer = 0.0


func _radar_target_velocity_kmh() -> Vector2:
	if _radar_target != null and _radar_target.has_method("get_velocity_vector_kmh"):
		return _radar_target.call("get_velocity_vector_kmh")
	return Vector2.ZERO


func get_lock_estimate() -> Dictionary:
	## Own-radar target estimate for missile datalink and AI memory. During the
	## one-second outside-cone tolerance, extrapolate the last live measurement.
	if not radar_locked or _radar_target == null or not is_instance_valid(_radar_target):
		return {}
	if target_in_cone:
		return {"position": _radar_target.global_position, "velocity_kmh": _radar_target_velocity_kmh()}
	var velocity_world_px_s: Vector2 = _radar_last_known_velocity_kmh * (GameUnits.PIXELS_PER_KM / 3600.0)
	return {
		"position": _radar_last_known_position + velocity_world_px_s * _radar_outside_timer,
		"velocity_kmh": _radar_last_known_velocity_kmh,
	}


func set_touch_target_heading(heading_rad: float) -> void:
	touch_heading_active = true
	touch_target_heading_rad = wrapf(heading_rad, -PI, PI)


func clear_touch_target_heading() -> void:
	touch_heading_active = false


func _update_steering(delta: float) -> void:
	var target := 0.0
	if ai_controlled:
		target = clampf(ai_steer_input, -1.0, 1.0)
	else:
		var left := Input.is_action_pressed("move_left")
		var right := Input.is_action_pressed("move_right")
		# Keyboard steering overrides a pending touch heading.
		if touch_heading_active and (left or right):
			touch_heading_active = false
		if touch_heading_active:
			var current_heading := rotation - PI * 0.5
			var heading_error := wrapf(touch_target_heading_rad - current_heading, -PI, PI)
			if absf(heading_error) <= deg_to_rad(touch_heading_deadband_deg):
				target = 0.0
			else:
				target = clampf(heading_error / deg_to_rad(maxf(touch_full_turn_error_deg, 1.0)), -1.0, 1.0)
		else:
			if right and not left:
				target = 1.0
			elif left and not right:
				target = -1.0
			# Both keys held, or neither held: target 0 (centre).
	steer = move_toward(steer, target, steer_rate_per_s * delta)


## Air-drag multiplier from the supersonic wave-drag curve. It is 1 at or below
## the configured start speed, then grows smoothly with the square of speed.
func _wave_drag_multiplier(speed: float) -> float:
	if wave_drag_coeff <= 0.0 or speed <= GameConfig.SUPERSONIC_DRAG_START_KMH:
		return 1.0
	var speed_ratio := speed / GameConfig.SUPERSONIC_DRAG_START_KMH
	return 1.0 + wave_drag_coeff * (speed_ratio * speed_ratio - 1.0)


func _update_speed(delta: float) -> void:
	var n := _clamped_missile_count()
	var load_slots := float(maxi(max_missile_count, 1))
	var mass_ratio := 1.0 + full_load_mass_increase * float(n) / load_slots
	# Store drag scales linearly with missile count. The full-load drag factor
	# is derived from the required full-load AB top speed, including wave drag.
	var ab_top := maxf(ab_top_speed_kmh, 1.0)
	var dry_top := maxf(dry_top_speed_kmh, 1.0)
	var full_load_top := maxf(full_load_ab_top_speed_kmh, 1.0)
	var ab_reference_drag := ab_top * ab_top * _wave_drag_multiplier(ab_top)
	var full_load_drag_factor := ab_reference_drag / (full_load_top * full_load_top * _wave_drag_multiplier(full_load_top))
	var drag_factor := 1.0 + (full_load_drag_factor - 1.0) * float(n) / load_slots

	# Empty-aircraft thrust acceleration (before dividing by mass ratio). Both
	# the base drag coefficient and dry thrust are calibrated so the configured
	# dry, clean-AB and full-load-AB top speeds remain the straight-line limits.
	var drag_coefficient := empty_ab_acceleration_kmh_s / ab_reference_drag
	var empty_dry_acceleration := drag_coefficient * dry_top * dry_top * _wave_drag_multiplier(dry_top)
	var thrust_acceleration_empty := empty_ab_acceleration_kmh_s
	if not afterburner:
		thrust_acceleration_empty = empty_dry_acceleration * (throttle_percent / 100.0)

	# Induced drag follows the ACTUAL load factor produced by the turn, not the
	# raw rudder input. A lift-limited low-speed turn therefore pays only for
	# the G it can actually generate.
	var load_ratio := clampf(absf(current_g) / maxf(max_g, 0.001), 0.0, 1.0)
	var turn_drag_multiplier := 1.0 + full_turn_extra_drag * load_ratio * load_ratio
	var drag_acceleration := drag_coefficient * speed_kmh * speed_kmh * _wave_drag_multiplier(speed_kmh)
	drag_acceleration *= drag_factor * turn_drag_multiplier

	# Same store drag multiplier applies to both base and turning drag; mass
	# divides every acceleration term (including braking by drag).
	var dv_dt := (thrust_acceleration_empty - drag_acceleration) / mass_ratio
	speed_kmh = maxf(0.0, speed_kmh + dv_dt * delta)


func _update_heading(delta: float) -> void:
	var effective_steer := steer
	if is_zero_approx(effective_steer):
		current_g = 0.0
		return
	var speed_mps := speed_kmh / 3.6
	var turn_rate_cap := deg_to_rad(low_speed_turn_rate_cap_deg_s)
	var turn_rate_rad_s := turn_rate_cap
	if speed_mps > 0.0001:
		var g_limit := _available_g_limit(speed_kmh)
		turn_rate_rad_s = minf(turn_rate_cap, g_limit * GRAVITY_MPS2 / speed_mps)
	current_g = absf(effective_steer) * turn_rate_rad_s * speed_mps / GRAVITY_MPS2
	rotation = wrapf(rotation + effective_steer * turn_rate_rad_s * delta, -PI, PI)


func _lift_limited_g_limit(speed: float) -> float:
	var lift_fraction := clampf(speed / maxf(lift_corner_speed_kmh, 0.001), 0.0, 1.0)
	return minf(max_g, max_g * lift_fraction * lift_fraction)


func _available_g_limit(speed: float) -> float:
	var limit := _lift_limited_g_limit(speed)
	if speed < deep_stall_speed_kmh:
		var deep_fraction := clampf(speed / maxf(deep_stall_speed_kmh, 0.001), 0.0, 1.0)
		limit *= pow(deep_fraction, GameConfig.DEEP_STALL_LIFT_POWER)
	return limit


func _update_position(delta: float) -> void:
	# Scalar airspeed is always along the current nose direction (no sideslip).
	var speed_world_px_s := speed_kmh * GameUnits.PIXELS_PER_KM / 3600.0
	global_position += Vector2.UP.rotated(rotation) * speed_world_px_s * delta


func _trail_emission_world_position() -> Vector2:
	# Emit at the aircraft's own live world position. The former tail anchor
	# (~18 world px behind the body) coincides with the soft-follow camera's
	# steady lag, which made new particles look like they came from the screen
	# centre. This anchor follows the aircraft directly, never the camera.
	return global_position


func _update_aircraft_trail(delta: float) -> void:
	# White trail density: config value is emissions/s at 100% throttle.
	# Below 100% density scales linearly with throttle_percent; afterburner
	# uses 1.5x the 100% value. Particles then live independently in the world.
	if _particle_field == null or not alive:
		_particle_accumulator = 0.0
		return
	var density := 0.0
	if afterburner:
		density = afterburner_trail_rate * AFTERBURNER_TRAIL_MULTIPLIER
	else:
		density = afterburner_trail_rate * clampf(throttle_percent / 100.0, 0.0, 1.0)
	if density <= 0.0:
		_particle_accumulator = 0.0
		return
	_particle_accumulator += delta * density
	var emission_center := _trail_emission_world_position()
	while _particle_accumulator >= 1.0:
		_particle_accumulator -= 1.0
		_particle_field.call("spawn_aircraft_trail", emission_center)


func _clamped_missile_count() -> int:
	return clampi(missile_count, 0, maxi(max_missile_count, 0))


## Deep-stall state machine. Entry is speed < deep_stall_speed_kmh; recovery
## requires speed >= threshold + 10 km/h held for 0.3 s. While deep-stalled the
## available lift load is additionally scaled by (v / deep_stall_speed)^4.
func _update_deep_stall(delta: float) -> void:
	if not alive:
		return
	if not deep_stalled:
		if speed_kmh < deep_stall_speed_kmh:
			deep_stalled = true
			deep_stall_time_remaining = GameConfig.DEEP_STALL_TIME_LIMIT_SECONDS
			_deep_stall_recovery_timer = 0.0
			_deep_stall_shake_time = 0.0
	else:
		var recovery_speed := deep_stall_speed_kmh + GameConfig.DEEP_STALL_RECOVERY_MARGIN_KMH
		if speed_kmh >= recovery_speed:
			_deep_stall_recovery_timer += delta
			if _deep_stall_recovery_timer >= GameConfig.DEEP_STALL_RECOVERY_HOLD_SECONDS:
				deep_stalled = false
				deep_stall_time_remaining = GameConfig.DEEP_STALL_TIME_LIMIT_SECONDS
				_deep_stall_recovery_timer = 0.0
		else:
			_deep_stall_recovery_timer = 0.0

	if deep_stalled:
		deep_stall_time_remaining = maxf(0.0, deep_stall_time_remaining - delta)
		if deep_stall_time_remaining <= 0.0:
			destroy_aircraft()
			return
		# Visual-only sine wobble around the point-mass origin. Gameplay
		# rotation/radar/camera/collision are untouched.
		_deep_stall_shake_time += delta
		if _visual_root != null:
			var target_angle := deg_to_rad(GameConfig.DEEP_STALL_SHAKE_DEGREES) * sin(TAU * GameConfig.DEEP_STALL_SHAKE_HZ * _deep_stall_shake_time)
			_visual_root.rotation = target_angle
	else:
		_deep_stall_shake_time = 0.0
		if _visual_root != null:
			_visual_root.rotation = move_toward(_visual_root.rotation, 0.0, deg_to_rad(18.0) * delta)


func is_deep_stalled() -> bool:
	return deep_stalled


func get_deep_stall_time_remaining() -> float:
	return deep_stall_time_remaining


## Called by the missile manager after a successful launch. Performance values
## read _clamped_missile_count() every physics tick, so they change immediately.
func consume_missile() -> bool:
	if _clamped_missile_count() <= 0:
		return false
	missile_count = _clamped_missile_count() - 1
	return true


func get_velocity_vector_kmh() -> Vector2:
	return Vector2.UP.rotated(global_rotation) * speed_kmh


func _update_boundary_danger(delta: float) -> void:
	if not alive:
		return
	var band: float = GameUnits.km_to_world_pixels(GameUnits.BOUNDARY_BAND_KM)
	var position := global_position
	in_boundary_zone = (
		position.x < band or position.x > GameUnits.MAP_SIZE.x - band
		or position.y < band or position.y > GameUnits.MAP_SIZE.y - band
	)
	if not in_boundary_zone:
		boundary_time_remaining = GameConfig.BOUNDARY_LIMIT_SECONDS
		return
	boundary_time_remaining = maxf(0.0, boundary_time_remaining - delta)
	if boundary_time_remaining <= 0.0:
		destroy_aircraft()


## Called when a missile (or another lethal source) destroys this aircraft.
## Optional attacker identity is used only by the 5v5 kill feed.
func take_hit(attacker_unit_id: String = "", attacker_aircraft_id: String = "") -> void:
	destroy_aircraft(attacker_unit_id, attacker_aircraft_id)


## One real cannon hit from an attacker whose cannon.damage_per_hit is passed
## as damage. Hit points persist for the whole battle (no idle recovery) and
## the target is destroyed as soon as they reach zero. Emits cannon_hit_taken
## before any lethal destruction so the final hit still plays hit feedback.
func apply_cannon_hit(damage: float = 1.0, attacker_unit_id: String = "", attacker_aircraft_id: String = "") -> bool:
	if not alive or damage <= 0.0:
		return false
	_hit_points_remaining = maxf(_hit_points_remaining - damage, 0.0)
	cannon_hit_taken.emit(global_position)
	if _hit_points_remaining <= 0.0:
		destroy_aircraft(attacker_unit_id, attacker_aircraft_id)
		return true
	return false


func get_hit_points_remaining() -> float:
	return _hit_points_remaining


func get_max_hit_points() -> float:
	return _max_hit_points


func destroy_aircraft(attacker_unit_id: String = "", attacker_aircraft_id: String = "") -> void:
	if not alive:
		return
	last_killer_unit_id = attacker_unit_id
	last_killer_aircraft_id = attacker_aircraft_id
	alive = false
	deep_stalled = false
	deep_stall_time_remaining = 0.0
	_deep_stall_recovery_timer = 0.0
	if _visual_root != null:
		_visual_root.rotation = 0.0
	_hit_points_remaining = 0.0
	afterburner = false
	current_g = 0.0
	steer = 0.0
	radar_locked = false
	state = 0
	target_in_cone = false
	_radar_outside_timer = 0.0
	set_physics_process(false)
	visible = false
	destroyed.emit(global_position)


func _update_debug_loadout() -> void:
	if not debug_loadout_hotkeys or ai_controlled:
		return
	for i in range(DEBUG_LOADOUT_KEYS.size()):
		if i == 5:
			continue
		if i <= max_missile_count and Input.is_key_pressed(DEBUG_LOADOUT_KEYS[i]):
			missile_count = i
