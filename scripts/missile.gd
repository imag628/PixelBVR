extends Node2D

## One active-radar missile. All logic is a 2D point-mass abstraction:
## - launch velocity is inherited from the carrier
## - 6 s powered, then unpowered quadratic-drag glide
## - 20 G limit (5 G during the first 4 s launch deadtime), 60 deg/s low-speed guard
## - datalink / straight-search / inertial-search / active-track / inertial
## - active radar, always 12 km: autonomous search/acquisition (no datalink) +/-15 deg;
##   ACTIVE_TRACK and the DATALINK -> ACTIVE_TRACK handoff +/-45 deg; 1 s geometric tolerance; deterministic
##   distance-dependent delta-v gate with a 3 s low-quality grace period
## - speed self-destruct: once above 500 km/h, dropping to <=500 km/h ends flight;
##   there is NO age cap (proximity fuse radius 20 px)

signal finished(hit_target: bool)

enum Mode { DATALINK, STRAIGHT_SEARCH, INERTIAL_SEARCH, ACTIVE_TRACK, INERTIAL_NO_SEARCH }

const TEX_BOOST := preload("res://assets/sprites/aim_120d_boost.png")
const TEX_GLIDE := preload("res://assets/sprites/aim_120d_glide.png")
const GRAVITY_MPS2 := 9.80665
const KMH_TO_WORLD_PX_S := GameUnits.PIXELS_PER_KM / 3600.0

const SEEKER_ANGLE_EPSILON_RAD := 0.0001
## Deterministic active-radar lock quality: Δv is the absolute target-velocity
## component along the missile-to-target line of sight. Curve start (1km), power
## (3) and seeker geometric tolerance (1s) are global rules in GameConfig;
## per-missile required_dv endpoints are the actual gate values at q=1/no chaff,
## loaded by apply_config(). Quality roll and chaff then scale that gate.
## Default texture-space tail anchor for the unified 100x132 HD missile art.
const TRAIL_TAIL_OFFSET_LOCAL := Vector2(0.0, 58.0)
## Default world-space scale for the unified 100x132 (4x) missile art.
## All missiles now use the same displayed-size standard (0.09); per-missile
## config["visual"]["world_scale"] can still override it. Do not read camera
## zoom here: camera zoom scales the world naturally.
const MISSILE_WORLD_VISUAL_SCALE := 0.09

# Per-missile values (defaults equal the current aim_120d JSON; loaded by
# apply_config() before setup()). None of these are shared global rules.
var boost_texture: Texture2D = TEX_BOOST
var glide_texture: Texture2D = TEX_GLIDE
## Optional per-missile visual settings loaded from config["visual"].
## Defaults are the unified 4x HD standard: world scale 0.09 and a 58px
## texture-space tail anchor on the 100x132 canvas. The retired 1x sprites
## used 0.6 / 12px and are no longer present.
var visual_world_scale: float = MISSILE_WORLD_VISUAL_SCALE
var trail_tail_offset_px: float = TRAIL_TAIL_OFFSET_LOCAL.y
var power_seconds: float = 6.0
var boost_acceleration_kmh_s: float = 600.0
var drag_coeff: float = 1.8e-5
var turn_deadtime_seconds: float = 4.0
var turn_g_deadtime: float = 5.0
var turn_g_normal: float = 20.0
var turn_rate_cap_deg_s: float = 60.0
var lift_corner_speed_kmh: float = 674.3
var turn_drag_c: float = 3.0
var seeker_search_half_angle_deg: float = 15.0
var seeker_track_half_angle_deg: float = 45.0
var seeker_range_km: float = 12.0
var lock_req_min_dv_kmh: float = 20.0
## configured actual gate endpoints at q=1 and no chaff.
## At q=1/chaff_factor=1 the effective gate equals these
## configured values at 1km / seeker.range_km.
var lock_req_max_dv_kmh: float = 300.0
var lock_low_quality_grace_seconds: float = 3.0
var quality_roll_min: float = 0.8
var quality_roll_max: float = 1.2
var self_destruct_speed_kmh: float = 500.0
var fuse_radius_km: float = 0.2
var proximity_fuse_enabled: bool = true

var mode: int = Mode.INERTIAL_NO_SEARCH
var speed_kmh: float = 0.0
var age: float = 0.0
var alive: bool = true
## One uniform 0.8..1.2 roll made at launch and fixed for this missile's life.
var quality_roll: float = 1.0

var _player: Node2D
var _tracker: Node
var _target: Node2D
## 5v5 team ownership. Empty in legacy 1v1. Friendly-fire is disabled at the
## seeker and proximity-fuse layers as well as at the launch managers.
var _team_id: String = ""
var _launcher_unit_id: String = ""
var _launcher_aircraft_id: String = ""
## Set only when acquisition happened in autonomous search (blind launch or
## datalink-loss inertial search). Such a target bypasses IFF for the rest of
## this missile's track and proximity-fuse target hit; other friendlies stay
## protected. A purely radar/datalink-bound missile keeps the normal team filter.
var _autonomous_target: bool = false
var _chaff_field: Node
var _visual: Sprite2D
## Full-range proximity fuse (multi-target/new radar rule): every live aircraft
## in the missile's world, including the launcher and non-bound aircraft.
## The launcher is ignored until the missile has first flown clear of its own
## fuse radius, then re-entering that radius can destroy it.
var _launcher_fuse_armed: bool = false
var _aircraft_prev_positions: Dictionary = {}

var _last_est_position: Vector2 = Vector2.ZERO
var _last_est_velocity_kmh: Vector2 = Vector2.ZERO

var _inertial_base: Vector2 = Vector2.ZERO
var _inertial_velocity_kmh: Vector2 = Vector2.ZERO
var _inertial_age: float = 0.0
## In inertial modes, keep the last valid predicted-intercept point. When the
## lead solution disappears later (e.g. the gliding missile becomes slower than
## the extrapolated target), fall back to this fixed point instead of jumping
## to the virtual target's current position (which caused a sharp late turn).
var _inertial_aim_point: Vector2 = Vector2.ZERO
var _has_inertial_aim_point: bool = false

var _active_inside: bool = true
var _active_tolerance: float = 0.0
var _last_active_position: Vector2 = Vector2.ZERO
var _last_active_velocity_kmh: Vector2 = Vector2.ZERO
var _low_quality_timer: float = 0.0
var _quality_valid: bool = false
var _current_delta_v: float = 0.0
var _current_required_dv: float = 0.0
var _current_margin: float = 0.0
var _current_chaff_factor: float = 1.0

var _prev_target_position: Vector2 = Vector2.ZERO
var _has_exceeded_500: bool = false
var _particle_field: Node
var _trail_rate: float = 25.0
var _trail_accumulator: float = 0.0


func _ready() -> void:
	_visual = Sprite2D.new()
	_visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_visual.texture = boost_texture
	_visual.scale = Vector2.ONE * visual_world_scale
	add_child(_visual)


## Load the per-missile JSON entry before setup(). Missing optional values keep
## the current aim_120d defaults; global rules stay in GameConfig constants.
func apply_config(config: Dictionary) -> void:
	if config.is_empty():
		return
	var visual: Dictionary = config.get("visual", {})
	var boost_path := str(visual.get("boost_sprite", ""))
	if not boost_path.is_empty() and ResourceLoader.exists(boost_path):
		var loaded_boost := load(boost_path) as Texture2D
		if loaded_boost != null:
			boost_texture = loaded_boost
	var glide_path := str(visual.get("glide_sprite", ""))
	if not glide_path.is_empty() and ResourceLoader.exists(glide_path):
		var loaded_glide := load(glide_path) as Texture2D
		if loaded_glide != null:
			glide_texture = loaded_glide
	visual_world_scale = maxf(float(visual.get("world_scale", visual_world_scale)), 0.001)
	trail_tail_offset_px = float(visual.get("tail_offset_px", trail_tail_offset_px))
	_trail_rate = float(visual.get("trail_rate", _trail_rate))
	var propulsion: Dictionary = config.get("propulsion", {})
	power_seconds = maxf(float(propulsion.get("power_seconds", power_seconds)), 0.001)
	boost_acceleration_kmh_s = float(propulsion.get("boost_acceleration_kmh_s", boost_acceleration_kmh_s))
	drag_coeff = maxf(float(propulsion.get("drag_coeff", drag_coeff)), 0.0)
	self_destruct_speed_kmh = maxf(float(propulsion.get("self_destruct_speed_kmh", self_destruct_speed_kmh)), 0.0)
	var agility: Dictionary = config.get("agility", {})
	turn_g_normal = maxf(float(agility.get("turn_g_normal", turn_g_normal)), 0.001)
	turn_g_deadtime = maxf(float(agility.get("turn_g_deadtime", turn_g_deadtime)), 0.001)
	turn_deadtime_seconds = maxf(float(agility.get("turn_deadtime_seconds", turn_deadtime_seconds)), 0.0)
	turn_rate_cap_deg_s = maxf(float(agility.get("turn_rate_cap_deg_s", turn_rate_cap_deg_s)), 0.001)
	lift_corner_speed_kmh = maxf(float(agility.get("lift_corner_speed_kmh", lift_corner_speed_kmh)), 1.0)
	turn_drag_c = maxf(float(agility.get("turn_drag_c", turn_drag_c)), 0.0)
	var seeker: Dictionary = config.get("seeker", {})
	seeker_range_km = maxf(float(seeker.get("range_km", seeker_range_km)), 0.001)
	seeker_search_half_angle_deg = clampf(float(seeker.get("search_half_angle_deg", seeker_search_half_angle_deg)), 0.1, 180.0)
	seeker_track_half_angle_deg = clampf(float(seeker.get("track_half_angle_deg", seeker_track_half_angle_deg)), 0.1, 180.0)
	var lock_quality: Dictionary = config.get("lock_quality", {})
	quality_roll_min = maxf(float(lock_quality.get("quality_roll_min", quality_roll_min)), 0.001)
	quality_roll_max = maxf(float(lock_quality.get("quality_roll_max", quality_roll_max)), quality_roll_min)
	lock_req_min_dv_kmh = maxf(float(lock_quality.get("required_dv_min_kmh", lock_req_min_dv_kmh)), 0.0)
	lock_req_max_dv_kmh = maxf(float(lock_quality.get("required_dv_max_kmh", lock_req_max_dv_kmh)), lock_req_min_dv_kmh)
	lock_low_quality_grace_seconds = maxf(float(lock_quality.get("low_quality_grace_seconds", lock_low_quality_grace_seconds)), 0.001)
	var warhead: Dictionary = config.get("warhead", {})
	fuse_radius_km = maxf(float(warhead.get("fuse_radius_km", fuse_radius_km)), 0.0)
	proximity_fuse_enabled = bool(warhead.get("proximity_fuse_enabled", proximity_fuse_enabled))
	if _visual != null:
		_visual.texture = boost_texture
		_visual.scale = Vector2.ONE * visual_world_scale


func setup(player_node: Node2D, tracker_node: Node, target_node: Node2D, particle_field: Node = null, trail_rate: float = 25.0, chaff_field: Node = null) -> void:
	_player = player_node
	_tracker = tracker_node
	_team_id = str(player_node.get("team_id"))
	_launcher_unit_id = str(player_node.get("unit_id"))
	_launcher_aircraft_id = str(player_node.get("aircraft_id"))
	_autonomous_target = false
	_target = target_node
	if _target != null and not _team_id.is_empty() and str(_target.get("team_id")) == _team_id:
		_target = null
	_chaff_field = chaff_field
	_particle_field = particle_field
	_trail_rate = trail_rate
	quality_roll = randf_range(quality_roll_min, maxf(quality_roll_max, quality_roll_min))
	global_position = _player.global_position
	rotation = _player.global_rotation
	speed_kmh = float(_player.get("speed_kmh"))
	_has_exceeded_500 = speed_kmh > self_destruct_speed_kmh
	age = 0.0
	alive = true
	_prev_target_position = _target.global_position if _target != null else global_position
	_launcher_fuse_armed = false
	_aircraft_prev_positions.clear()

	if _target != null and _datalink_available():
		mode = Mode.DATALINK
		var estimate: Dictionary = _get_datalink_estimate()
		if not estimate.is_empty():
			_last_est_position = estimate["position"]
			_last_est_velocity_kmh = estimate["velocity_kmh"]
		else:
			_last_est_position = global_position
			_last_est_velocity_kmh = Vector2.ZERO
	else:
		mode = Mode.STRAIGHT_SEARCH


func _physics_process(delta: float) -> void:
	if not alive or delta <= 0.0:
		return
	var target_alive := _target_is_alive()
	if _target != null and not target_alive:
		_handle_dead_target()

	var previous_position := global_position
	var previous_target_position := _prev_target_position
	if target_alive:
		_prev_target_position = _target.global_position

	_update_mode(delta)
	var estimate := _current_estimate()
	var actual_g := 0.0
	if not estimate.is_empty():
		actual_g = _turn_toward_estimate(estimate, delta)

	_update_speed(actual_g, delta)
	_move(delta)

	# Full-range proximity fuse: do not limit detonation to the bound target.
	# Any aircraft inside the fuse (including non-bound aircraft, friendlies and
	# the launcher after it has flown clear once) is destroyed together, and the
	# missile ends immediately.
	if _check_full_range_fuse(previous_position):
		_finish(true)
		return

	age += delta
	if speed_kmh > self_destruct_speed_kmh:
		_has_exceeded_500 = true
	# "Dropping to 500" is a terminal-glide limit: a missile fired from a slow
	# carrier below 500 can accelerate out instead of exploding on launch.
	# No 40-second lifetime cap: only the speed criterion ends an unpowered flyout.
	# A missile launched slower than 500 km/h first accelerates above the threshold;
	# only a later drop to <=500 km/h triggers self-destruction.
	if _has_exceeded_500 and speed_kmh <= self_destruct_speed_kmh:
		_finish(false)
		return

	if _visual != null:
		_visual.texture = boost_texture if age < power_seconds else glide_texture

	_emit_boost_trail(delta)


func _emit_boost_trail(delta: float) -> void:
	# Dark-red threat trail only during the 6 s powered phase. Particles are
	# anchored near the missile tail/nozzle in world space and live independently.
	if _particle_field == null or age >= power_seconds:
		_trail_accumulator = 0.0
		return
	_trail_accumulator += delta * _trail_rate
	# Per-missile texture-space tail anchor scales with the visual so it stays
	# at the visible nozzle for both 1x and 4x HD canvases.
	var emission_center: Vector2 = to_global(Vector2(0.0, trail_tail_offset_px * _visual.scale.y))
	while _trail_accumulator >= 1.0:
		_trail_accumulator -= 1.0
		_particle_field.call("spawn_missile", emission_center)


func _update_mode(delta: float) -> void:
	match mode:
		Mode.DATALINK:
			# While the carrier datalink is available, hand off to the missile's
			# own active tracker as soon as the target enters the ACTIVE_TRACK
			# geometry: +/-45 deg and 12 km. The +/-15 deg autonomous-search angle
			# does not apply while datalink is in use.
			if _target_in_track_envelope():
				_begin_active_track()
			elif _datalink_available():
				var estimate: Dictionary = _get_datalink_estimate()
				if not estimate.is_empty():
					_last_est_position = estimate["position"]
					_last_est_velocity_kmh = estimate["velocity_kmh"]
			else:
				# Datalink lost and the target is not in the +/-45 deg / 12 km
				# sector (otherwise the branch above would have gone active).
				# Enter inertial search, whose autonomous acquisition uses +/-15 deg.
				_begin_inertial_search(_last_est_position, _last_est_velocity_kmh)
		Mode.STRAIGHT_SEARCH:
			_try_acquire_target()
		Mode.INERTIAL_SEARCH:
			if _try_acquire_target():
				pass
			else:
				_inertial_age += delta
		Mode.ACTIVE_TRACK:
			if _target_in_track_envelope():
				_active_inside = true
				_active_tolerance = 0.0
				_last_active_position = _target.global_position
				_last_active_velocity_kmh = _target_velocity_kmh()
				_refresh_lock_quality()
				if _current_margin >= 0.0:
					_low_quality_timer = 0.0
				else:
					_low_quality_timer += delta
					if _low_quality_timer >= lock_low_quality_grace_seconds:
						_begin_inertial_no_search(_last_active_position, _last_active_velocity_kmh)
			else:
				if _active_inside:
					_active_inside = false
					_active_tolerance = 0.0
					_reset_lock_quality()
				_active_tolerance += delta
				if _active_tolerance >= GameConfig.SEEKER_GEOMETRIC_TOLERANCE_SECONDS:
					# Keep the extrapolated point reached during the 1 s tolerance
					# so switching to permanent inertial does not jump backwards.
					var extrapolated_position := _last_active_position + _velocity_kmh_to_world_px_s(_last_active_velocity_kmh) * _active_tolerance
					_begin_inertial_no_search(extrapolated_position, _last_active_velocity_kmh)
		Mode.INERTIAL_NO_SEARCH:
			_inertial_age += delta


func _current_estimate() -> Dictionary:
	match mode:
		Mode.DATALINK:
			return {"position": _last_est_position, "velocity_kmh": _last_est_velocity_kmh}
		Mode.STRAIGHT_SEARCH:
			return {}
		Mode.INERTIAL_SEARCH, Mode.INERTIAL_NO_SEARCH:
			return _inertial_estimate()
		Mode.ACTIVE_TRACK:
			if _active_inside:
				return {
					"position": _target.global_position,
					"velocity_kmh": _target_velocity_kmh(),
				}
			return _active_tolerance_estimate()
	return {}


func _inertial_estimate() -> Dictionary:
	return {
		"position": _inertial_base + _velocity_kmh_to_world_px_s(_inertial_velocity_kmh) * _inertial_age,
		"velocity_kmh": _inertial_velocity_kmh,
	}


func _active_tolerance_estimate() -> Dictionary:
	return {
		"position": _last_active_position + _velocity_kmh_to_world_px_s(_last_active_velocity_kmh) * _active_tolerance,
		"velocity_kmh": _last_active_velocity_kmh,
	}


func _begin_active_track() -> void:
	mode = Mode.ACTIVE_TRACK
	_active_inside = true
	_active_tolerance = 0.0
	_last_active_position = _target.global_position
	_last_active_velocity_kmh = _target_velocity_kmh()
	_low_quality_timer = 0.0
	_refresh_lock_quality()


func _begin_inertial_search(base_position: Vector2, velocity_kmh: Vector2) -> void:
	mode = Mode.INERTIAL_SEARCH
	# Autonomous search is no longer bound to the original datalink target.
	# Clearing it lets the seeker consider every aircraft in the world.
	_target = null
	_autonomous_target = false
	_inertial_base = base_position
	_inertial_velocity_kmh = velocity_kmh
	_inertial_age = 0.0
	_has_inertial_aim_point = false
	_reset_lock_quality()


func _begin_inertial_no_search(base_position: Vector2, velocity_kmh: Vector2) -> void:
	mode = Mode.INERTIAL_NO_SEARCH
	_inertial_base = base_position
	_inertial_velocity_kmh = velocity_kmh
	_inertial_age = 0.0
	_has_inertial_aim_point = false
	_reset_lock_quality()


func _target_in_search_envelope() -> bool:
	return _target_in_seeker_envelope(seeker_search_half_angle_deg)


func _target_in_track_envelope() -> bool:
	return _target_in_seeker_envelope(seeker_track_half_angle_deg)


func _target_in_seeker_envelope(half_angle_deg: float) -> bool:
	return _candidate_in_seeker_envelope(_target, half_angle_deg)


func _candidate_in_seeker_envelope(candidate: Node2D, half_angle_deg: float) -> bool:
	if candidate == null or not is_instance_valid(candidate) or not bool(candidate.get("alive")):
		return false
	# A seeker never immediately acquires its own launch aircraft.
	if candidate == _player:
		return false
	# Autonomous search has no IFF at all. Once it has acquired a target that
	# way, that target remains trackable even if it is a friend; radar/datalink
	# launched missiles without an autonomous acquisition still filter friends.
	var ignores_iff := _in_autonomous_search() or (mode == Mode.ACTIVE_TRACK and _autonomous_target)
	if not ignores_iff and not _team_id.is_empty() and str(candidate.get("team_id")) == _team_id:
		return false
	var to_target: Vector2 = candidate.global_position - global_position
	var distance := to_target.length()
	if distance > GameUnits.km_to_world_pixels(seeker_range_km):
		return false
	if distance <= 0.0001:
		return true
	var forward := Vector2.UP.rotated(rotation)
	return absf(wrapf(forward.angle_to(to_target), -PI, PI)) <= deg_to_rad(half_angle_deg) + SEEKER_ANGLE_EPSILON_RAD


## First acquisition for an unbound (unlocked-launch) missile: its own seeker
## may pick any live radar target entering the +/-15 deg / seeker-range search
## envelope. A bound missile keeps its original target until that target dies.
func _try_acquire_target() -> bool:
	if _target != null:
		if _target_is_alive() and _target_in_seeker_envelope(seeker_search_half_angle_deg):
			_autonomous_target = _in_autonomous_search() or _autonomous_target
			_begin_active_track()
			return true
		return false
	for candidate in _seeker_candidates():
		if _candidate_in_seeker_envelope(candidate, seeker_search_half_angle_deg):
			_target = candidate
			_autonomous_target = _in_autonomous_search()
			_prev_target_position = candidate.global_position
			_begin_active_track()
			return true
	return false


func _seeker_candidates() -> Array:
	# During autonomous search the missile has no datalink target list and no
	# IFF: every live aircraft in the world (except its launcher, rejected by
	# the envelope test) is a seeker candidate, friend or foe.
	if _in_autonomous_search() and _player != null and is_instance_valid(_player):
		var autonomous_candidates: Array = []
		var world := _player.get_parent()
		if world != null:
			for child in world.get_children():
				var aircraft := child as Node2D
				if aircraft == null or aircraft == _player or not is_instance_valid(aircraft):
					continue
				if not aircraft.has_method("take_hit") or not aircraft.has_method("get_velocity_vector_kmh"):
					continue
				autonomous_candidates.append(aircraft)
		return autonomous_candidates
	if _tracker == null or not is_instance_valid(_tracker) or not _tracker.has_method("get_seeker_targets"):
		return []
	return _tracker.call("get_seeker_targets")


func _in_autonomous_search() -> bool:
	return mode == Mode.STRAIGHT_SEARCH or mode == Mode.INERTIAL_SEARCH


## Legacy TargetTracker: `state == 1` plus get_lock_estimate().
## New RadarSystem: per-bound-target datalink availability/estimate.
func _datalink_available() -> bool:
	if not _target_is_alive() or _tracker == null or not is_instance_valid(_tracker):
		return false
	if _tracker.has_method("is_datalink_available_for"):
		return bool(_tracker.call("is_datalink_available_for", _target))
	return int(_tracker.get("state")) == 1


func _get_datalink_estimate() -> Dictionary:
	if _target == null or _tracker == null or not is_instance_valid(_tracker):
		return {}
	if _tracker.has_method("get_datalink_estimate_for"):
		return _tracker.call("get_datalink_estimate_for", _target)
	if int(_tracker.get("state")) == 1:
		return _tracker.call("get_lock_estimate")
	return {}


func _uses_radar_system_interface() -> bool:
	return _tracker != null and is_instance_valid(_tracker) and _tracker.has_method("get_datalink_estimate_for")


func _turn_toward_estimate(estimate: Dictionary, delta: float) -> float:
	var desired_direction := _desired_direction(estimate["position"], estimate["velocity_kmh"])
	# rotation = 0 is nose up; Vector2.UP.rotated(r).angle() = r - PI/2.
	var desired_rotation := desired_direction.angle() + PI * 0.5
	var angle_error := wrapf(desired_rotation - rotation, -PI, PI)
	var speed_mps := speed_kmh / 3.6
	var phase_g_limit := turn_g_deadtime if age < turn_deadtime_seconds else turn_g_normal
	var g_limit := minf(phase_g_limit, _missile_lift_g_limit(speed_kmh))
	var max_turn_rate := deg_to_rad(turn_rate_cap_deg_s)
	if speed_mps > 0.0001:
		max_turn_rate = minf(max_turn_rate, g_limit * GRAVITY_MPS2 / speed_mps)
	var turn_angle := clampf(angle_error, -max_turn_rate * delta, max_turn_rate * delta)
	rotation = wrapf(rotation + turn_angle, -PI, PI)
	var actual_rate := absf(turn_angle) / delta
	return actual_rate * speed_mps / GRAVITY_MPS2


## Missile lift model: no stall/deep-stall, but below the lift corner the
## available aerodynamic load factor falls with speed squared. At/above the
## corner the structural phase limit (5G deadtime, 20G normal) applies.
func _missile_lift_g_limit(speed: float) -> float:
	var lift_fraction := clampf(speed / maxf(lift_corner_speed_kmh, 0.001), 0.0, 1.0)
	return minf(turn_g_normal, turn_g_normal * lift_fraction * lift_fraction)


func _desired_direction(target_position: Vector2, target_velocity_kmh: Vector2) -> Vector2:
	# Lead pursuit: solve |r + v_t*t| = v_m*t for the earliest positive intercept.
	# If there is no real positive solution, inertial modes hold their last
	# valid predicted-intercept point so the trajectory stays smooth; other
	# modes fall back to pure pursuit as before.
	var vt_world := _velocity_kmh_to_world_px_s(target_velocity_kmh)
	var vm_world := speed_kmh * KMH_TO_WORLD_PX_S
	var r := target_position - global_position
	var aim := target_position
	var has_intercept := false
	if vm_world > 0.0001:
		var a := vt_world.length_squared() - vm_world * vm_world
		var b := 2.0 * r.dot(vt_world)
		var c := r.length_squared()
		var intercept_time := -1.0
		if absf(a) < 1.0e-9:
			if b < -1.0e-9:
				intercept_time = -c / b
		else:
			var discriminant := b * b - 4.0 * a * c
			if discriminant >= 0.0:
				var root := sqrt(discriminant)
				for candidate in [(-b - root) / (2.0 * a), (-b + root) / (2.0 * a)]:
					if candidate > 0.0001 and (intercept_time < 0.0 or candidate < intercept_time):
						intercept_time = candidate
		if intercept_time > 0.0:
			aim = target_position + vt_world * intercept_time
			has_intercept = true
	var inertial_mode := mode == Mode.INERTIAL_SEARCH or mode == Mode.INERTIAL_NO_SEARCH
	if inertial_mode:
		if has_intercept:
			_inertial_aim_point = aim
			_has_inertial_aim_point = true
		elif _has_inertial_aim_point:
			aim = _inertial_aim_point
	var direction := aim - global_position
	if direction.is_zero_approx():
		direction = Vector2.UP.rotated(rotation)
	return direction.normalized()


func _update_speed(actual_g: float, delta: float) -> void:
	var thrust_acceleration := boost_acceleration_kmh_s if age < power_seconds else 0.0
	var turn_factor := 1.0 + turn_drag_c * pow(actual_g / maxf(turn_g_normal, 0.001), 2.0)
	var drag_acceleration := drag_coeff * speed_kmh * speed_kmh * turn_factor
	speed_kmh = maxf(0.0, speed_kmh + (thrust_acceleration - drag_acceleration) * delta)


func _move(delta: float) -> void:
	global_position += Vector2.UP.rotated(rotation) * speed_kmh * KMH_TO_WORLD_PX_S * delta


func get_lock_quality_metrics() -> Dictionary:
## DV/MARGIN are only defined while ACTIVE_TRACK has the target inside the
## missile's own radar envelope. Quality roll is always available
## for debug readouts once the missile exists.
	if not _quality_valid:
		return {"valid": false, "quality": quality_roll, "chaff_factor": _current_chaff_factor}
	return {
		"valid": true,
		"quality": quality_roll,
		"chaff_factor": _current_chaff_factor,
		"delta_v": _current_delta_v,
		"required_dv": _current_required_dv,
		"margin": _current_margin,
		"low_quality_time": _low_quality_timer,
	}


func _reset_lock_quality() -> void:
	_quality_valid = false
	_low_quality_timer = 0.0
	_current_delta_v = 0.0
	_current_required_dv = 0.0
	_current_margin = 0.0
	_current_chaff_factor = 1.0


func _refresh_lock_quality() -> void:
	var to_target := _target.global_position - global_position
	var delta_v := 0.0
	if not to_target.is_zero_approx():
		# Target radial speed along the missile-to-target line of sight.
		# Perpendicular crossing contributes zero; head-on and tail-chase both
		# contribute the target's speed component along that line.
		var los := to_target.normalized()
		delta_v = absf(_target_velocity_kmh().dot(los))
	var distance_km := global_position.distance_to(_target.global_position) / GameUnits.PIXELS_PER_KM
	var distance_fraction := clampf(
		(distance_km - GameConfig.LOCK_REQ_START_KM) / maxf(seeker_range_km - GameConfig.LOCK_REQ_START_KM, 0.001),
		0.0,
		1.0
	)
	var required_dv := lock_req_min_dv_kmh
	required_dv += (lock_req_max_dv_kmh - lock_req_min_dv_kmh) * pow(distance_fraction, GameConfig.LOCK_REQ_CURVE_POWER)
	var chaff_factor := 1.0
	if _chaff_field != null and is_instance_valid(_chaff_field) and _chaff_field.has_method("get_chaff_factor"):
		if _uses_radar_system_interface() and _chaff_field.has_method("get_target_chaff_factor"):
			# New radar missile: use the new radar's +/-7.5 deg corridor factor
			# from the missile's own position toward its bound target. Formal
			# legacy modes keep the old missile-seeker chaff rule below.
			chaff_factor = clampf(float(_chaff_field.call("get_target_chaff_factor", global_position, _target.global_position)), 0.01, 1.0)
		else:
			var forward := Vector2.UP.rotated(rotation)
			chaff_factor = clampf(float(_chaff_field.call("get_chaff_factor", global_position, seeker_range_km, forward, seeker_track_half_angle_deg)), 0.01, 1.0)
	_current_chaff_factor = chaff_factor
	# required_dv is interpolated directly from the configured actual gate
	# endpoints (q=1, no chaff). Only the per-missile quality roll and chaff
	# factor still scale that gate (both <=1, so they only raise the requirement).
	var effective_quality := maxf(quality_roll * chaff_factor, 0.01)
	required_dv /= effective_quality
	_current_delta_v = delta_v
	_current_required_dv = required_dv
	_current_margin = delta_v - required_dv
	_quality_valid = true


func _segment_passes_within_fuse(relative_start: Vector2, relative_end: Vector2) -> bool:
	var segment := relative_end - relative_start
	var denominator := segment.length_squared()
	var t := 0.0
	if denominator > 0.000001:
		t = clampf(-relative_start.dot(segment) / denominator, 0.0, 1.0)
	var closest := relative_start + segment * t
	if proximity_fuse_enabled:
		return closest.length() <= GameUnits.km_to_world_pixels(fuse_radius_km)
	# Direct contact only for a fuse-disabled missile; every aircraft is a point mass.
	return closest.length_squared() <= 0.00000001


func _fuse_clearance_world() -> float:
	if proximity_fuse_enabled:
		return GameUnits.km_to_world_pixels(fuse_radius_km)
	return 0.001


func _check_full_range_fuse(previous_position: Vector2) -> bool:
	if _player == null or not is_instance_valid(_player):
		return false
	var world := _player.get_parent()
	if world == null:
		return false
	var launcher := _player
	var clearance := _fuse_clearance_world()
	var launcher_was_armed := _launcher_fuse_armed
	if not _launcher_fuse_armed and global_position.distance_to(launcher.global_position) > clearance + 0.001:
		_launcher_fuse_armed = true
	var hits: Array[Node2D] = []
	for child in world.get_children():
		var aircraft := child as Node2D
		if aircraft == null or not is_instance_valid(aircraft):
			continue
		if not aircraft.has_method("take_hit") or not aircraft.has_method("get_velocity_vector_kmh"):
			continue
		if not bool(aircraft.get("alive")):
			continue
		var same_team := not _team_id.is_empty() and str(aircraft.get("team_id")) == _team_id
		# Autonomous acquisition treats its chosen target as valid regardless
		# of IFF; other same-team aircraft remain protected by the normal rule.
		if same_team and not (_autonomous_target and aircraft == _target):
			continue
		var id := int(aircraft.get_instance_id())
		var prev_pos: Vector2 = _aircraft_prev_positions.get(id, aircraft.global_position)
		if aircraft == launcher and not launcher_was_armed:
			continue
		if _segment_passes_within_fuse(previous_position - prev_pos, global_position - aircraft.global_position):
			hits.append(aircraft)
	# Store positions after testing so the next frame sweeps from this position.
	for child in world.get_children():
		var aircraft := child as Node2D
		if aircraft != null and is_instance_valid(aircraft) and aircraft.has_method("take_hit") and aircraft.has_method("get_velocity_vector_kmh"):
			_aircraft_prev_positions[int(aircraft.get_instance_id())] = aircraft.global_position
	if hits.is_empty():
		return false
	for aircraft in hits:
		if is_instance_valid(aircraft) and bool(aircraft.get("alive")) and aircraft.has_method("take_hit"):
			if _launcher_unit_id.is_empty():
				aircraft.call("take_hit")
			else:
				aircraft.call("take_hit", _launcher_unit_id, _launcher_aircraft_id)
	return true


func _target_velocity_kmh() -> Vector2:
	if _target != null and _target.has_method("get_velocity_vector_kmh"):
		return _target.call("get_velocity_vector_kmh")
	return Vector2.ZERO


func _target_is_alive() -> bool:
	return _target != null and is_instance_valid(_target) and bool(_target.get("alive"))


## True only when this missile's own active radar currently holds the target.
## The ACTIVE_TRACK mode includes the one-second out-of-envelope tolerance;
## a permanent loss (low-quality grace expiry or tolerance expiry) leaves this mode and
## therefore stops the incoming-missile warning.
func is_active_radar_threat() -> bool:
	return alive and mode == Mode.ACTIVE_TRACK


## The target may be destroyed by another missile while this one is still in
## flight. Do not vanish with it: keep flying (inertial last estimate, or
## straight if never acquired) until the normal self-destruct conditions.
func _handle_dead_target() -> void:
	match mode:
		Mode.DATALINK:
			_begin_inertial_no_search(_last_est_position, _last_est_velocity_kmh)
		Mode.INERTIAL_SEARCH:
			var estimate_inertial := _inertial_estimate()
			var inertial_position: Vector2 = estimate_inertial["position"]
			var inertial_velocity: Vector2 = estimate_inertial["velocity_kmh"]
			_begin_inertial_no_search(inertial_position, inertial_velocity)
		Mode.ACTIVE_TRACK:
			var estimate_active: Dictionary
			if _active_inside:
				estimate_active = {"position": _last_active_position, "velocity_kmh": _last_active_velocity_kmh}
			else:
				estimate_active = _active_tolerance_estimate()
			var active_position: Vector2 = estimate_active["position"]
			var active_velocity: Vector2 = estimate_active["velocity_kmh"]
			_begin_inertial_no_search(active_position, active_velocity)
		_:
			pass


func _velocity_kmh_to_world_px_s(velocity_kmh: Vector2) -> Vector2:
	return velocity_kmh * KMH_TO_WORLD_PX_S


func _finish(hit_target: bool) -> void:
	if not alive:
		return
	alive = false
	_reset_lock_quality()
	hide()
	finished.emit(hit_target)
