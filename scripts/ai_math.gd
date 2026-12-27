class_name AIMath
extends RefCounted

## Pure math / precomputation helpers for the scripted enemy AI.
## All simulators use the same constants as FlightController/Missile where
## possible and are cached per matchup; they never read live hidden state.

const G := 9.80665
const PIXELS_PER_KM := 100.0
static var CACHE: Dictionary = {}


static func _wrap_angle(a: float) -> float:
	return wrapf(a, -PI, PI)


static func _kmh_to_world_px_s(v_kmh: Vector2) -> Vector2:
	return v_kmh * (PIXELS_PER_KM / 3600.0)


## Solve a gun/missile intercept: shooter at shooter_pos with carrier velocity
## shooter_vel_kmh, target at target_pos/target_vel_kmh, projectile speed s.
## Returns {valid, time, direction, point}. Units: positions world px, speeds
## km/h. direction is a world-space unit vector from shooter toward the lead
## point. If no positive solution exists valid=false and direction points at
## the current target position.
static func intercept(shooter_pos: Vector2, shooter_vel_kmh: Vector2, target_pos: Vector2, target_vel_kmh: Vector2, projectile_speed_kmh: float, max_time: float = 20.0) -> Dictionary:
	var p := target_pos - shooter_pos
	var rel_v_kmh := target_vel_kmh - shooter_vel_kmh
	var v := _kmh_to_world_px_s(rel_v_kmh)
	var s := projectile_speed_kmh / 36.0
	var a := v.length_squared() - s * s
	var b := 2.0 * p.dot(v)
	var c := p.length_squared()
	var t := -1.0
	if absf(a) < 0.000001:
		if absf(b) > 0.000001:
			var tl := -c / b
			if tl > 0.00001:
				t = tl
	else:
		var disc := b * b - 4.0 * a * c
		if disc >= 0.0:
			var root := sqrt(disc)
			var t1 := (-b - root) / (2.0 * a)
			var t2 := (-b + root) / (2.0 * a)
			for cand in [t1, t2]:
				if cand > 0.00001 and (t < 0.0 or cand < t):
					t = cand
	if t > 0.0 and t <= max_time:
		var rel_pos_at_t := p + v * t
		if rel_pos_at_t.length_squared() > 0.000001:
			var dir := rel_pos_at_t.normalized()
			return {"valid": true, "time": t, "direction": dir, "point": target_pos + _kmh_to_world_px_s(target_vel_kmh) * t}
	var fallback := p.normalized() if p.length_squared() > 0.000001 else Vector2.UP
	return {"valid": false, "time": 0.0, "direction": fallback, "point": target_pos}


static func _intercept_lead_dir(p: Vector2, target_v_kmh: Vector2, projectile_speed_kmh: float) -> Vector2:
	# Shim for the km-based precompute simulators: p is in km, target_v in km/h,
	# projectile_speed in km/h. Solve |p + Vt| = s t.
	var a := target_v_kmh.length_squared() - projectile_speed_kmh * projectile_speed_kmh
	var b := 2.0 * p.dot(target_v_kmh)
	var c := p.length_squared()
	var t := -1.0
	if absf(a) < 0.000001:
		if absf(b) > 0.000001 and -c / b > 0.0:
			t = -c / b
	else:
		var disc := b * b - 4.0 * a * c
		if disc >= 0.0:
			var r := sqrt(disc)
			for cand in [(-b - r) / (2.0 * a), (-b + r) / (2.0 * a)]:
				if cand > 0.000001 and (t < 0.0 or cand < t):
					t = cand
	if t > 0.0:
		var q := p + target_v_kmh * t
		if q.length_squared() > 0.000001:
			return q.normalized()
	var f := p.normalized() if p.length_squared() > 0.000001 else Vector2.RIGHT
	return f


## b = distance flown from launch at the aircraft's empty AB top speed until the
## missile's speed has decayed to 1000 km/h. Straight flight, powered boost
## included, measured from launch instant (seconds 0).
static func compute_preferred_b(aircraft_cfg: Dictionary, missile_cfg: Dictionary) -> float:
	var flight: Dictionary = aircraft_cfg.get("flight", {})
	var prop: Dictionary = missile_cfg.get("propulsion", {})
	var v := float(flight.get("ab_top_speed_kmh", 1500.0))
	var power := float(prop.get("power_seconds", 6.0))
	var boost := float(prop.get("boost_acceleration_kmh_s", 519.86038542))
	var k := float(prop.get("drag_coeff", 2.5672117798516493e-5))
	var dt := 0.01
	var t := 0.0
	var dist := 0.0
	var target_speed := 1000.0
	while t < 180.0:
		var thrust := boost if t < power else 0.0
		var dv := thrust - k * v * v
		v += dv * dt
		dist += v * dt / 3600.0
		t += dt
		if t > power and v <= target_speed:
			break
	return dist


static func compute_preferred_range(aircraft_cfg: Dictionary, missile_cfg: Dictionary) -> Dictionary:
	var a := float(missile_cfg.get("seeker", {}).get("range_km", 12.0))
	var b := compute_preferred_b(aircraft_cfg, missile_cfg)
	if b <= 0.0:
		b = a
	var low := a if a <= b else 0.7 * b
	return {"a": a, "b": b, "low": low, "high": b}


static func _ai_g_limit(speed_kmh: float, max_g: float, lift_corner: float, deep_speed: float) -> float:
	var frac := clampf(speed_kmh / maxf(lift_corner, 0.001), 0.0, 1.0)
	var g := minf(max_g, max_g * frac * frac)
	if speed_kmh < deep_speed:
		var df := clampf(speed_kmh / maxf(deep_speed, 0.001), 0.0, 1.0)
		g *= pow(df, 4.0)
	return g


static func _missile_g_limit(speed_kmh: float, g_normal: float, lift_corner: float) -> float:
	var frac := clampf(speed_kmh / maxf(lift_corner, 0.001), 0.0, 1.0)
	return minf(g_normal, g_normal * frac * frac)


## Simulate a head-on launch at separation d_km. If resume_at<100, the AI first
## reverses away for resume_at seconds, then waits its reaction delay D with
## heading held, then turns back toward the player (worst-case resume mission).
## Returns true if the missile hits.
static func _simulate_warning_case(d_km: float, resume_at: float, delay: float, player_cfg: Dictionary, missile_cfg: Dictionary, ai_cfg: Dictionary) -> bool:
	var pf: Dictionary = player_cfg.get("flight", {})
	var af: Dictionary = ai_cfg.get("flight", {})
	var al: Dictionary = ai_cfg.get("loadout", {})
	var prop: Dictionary = missile_cfg.get("propulsion", {})
	var ag: Dictionary = missile_cfg.get("agility", {})
	var seek: Dictionary = missile_cfg.get("seeker", {})
	var war: Dictionary = missile_cfg.get("warhead", {})
	var ai_vmax := float(af.get("full_load_ab_top_speed_kmh", af.get("ab_top_speed_kmh", 1500.0)))
	var player_vmax := float(pf.get("ab_top_speed_kmh", 1500.0))
	var ai_pos := Vector2(d_km, 0.0)
	var ai_heading := PI
	var ai_speed := ai_vmax
	var ai_steer := 0.0
	var ai_afterburner := true
	var ai_throttle := 100.0
	var ai_latched := false
	var steer_rate := float(af.get("steer_rate_per_s", 2.0))
	var ai_max_g := float(af.get("max_g", 9.0))
	var lift_corner := float(af.get("lift_corner_speed_kmh", 606.8))
	var deep_speed := float(af.get("deep_stall_speed_kmh", 280.0))
	var cap_rate := deg_to_rad(float(af.get("low_speed_turn_rate_cap_deg_s", 30.0)))
	var turn_c := float(af.get("full_turn_extra_drag", 2.515625))
	var ab_acc := float(af.get("empty_ab_acceleration_kmh_s", 47.63375))
	var dry_top := float(af.get("dry_top_speed_kmh", 1100.0))
	var ab_top := float(af.get("ab_top_speed_kmh", 1500.0))
	var full_load_boost := float(af.get("full_load_ab_top_speed_kmh", 1400.0))
	var full_mass_inc := float(af.get("full_load_mass_increase", 0.1))
	var load_slots := float(maxi(int(al.get("max_missile_count", 6)), 1))
	var n_missiles := float(int(al.get("max_missile_count", 6)))
	var mass_ratio := 1.0 + full_mass_inc * n_missiles / load_slots
	var drag_factor := 1.0 + (pow(ab_top / maxf(full_load_boost, 1.0), 2.0) - 1.0) * n_missiles / load_slots
	var dry_acc := ab_acc * pow(dry_top / ab_top, 2.0)
	var drag_k := ab_acc / (ab_top * ab_top)
	var m_pos := Vector2.ZERO
	var m_heading := 0.0
	var m_speed := player_vmax
	var m_age := 0.0
	var m_power := float(prop.get("power_seconds", 6.0))
	var m_boost := float(prop.get("boost_acceleration_kmh_s", 519.86038542))
	var m_drag := float(prop.get("drag_coeff", 2.5672117798516493e-5))
	var m_sd := float(prop.get("self_destruct_speed_kmh", 500.0))
	var m_dead := float(ag.get("turn_deadtime_seconds", 4.0))
	var m_g_dead := float(ag.get("turn_g_deadtime", 5.0))
	var m_g_norm := float(ag.get("turn_g_normal", 20.0))
	var m_cap := deg_to_rad(float(ag.get("turn_rate_cap_deg_s", 60.0)))
	var m_lift_corner := float(ag.get("lift_corner_speed_kmh", 674.3))
	var m_turn_c := float(ag.get("turn_drag_c", 1.0))
	var fuse := float(war.get("fuse_radius_km", 0.2))
	var m_exceeded := player_vmax > m_sd
	var dt := 0.05
	var steps := int(95.0 / dt)
	for step in range(steps):
		var t := step * dt
		# --- AI aircraft update (FlightController simplified, same constants) ---
		var desired := 0.0
		if t < resume_at:
			desired = 0.0
		elif t < resume_at + delay:
			desired = ai_heading
		else:
			desired = PI
		var err := _wrap_angle(desired - ai_heading)
		var err_deg := rad_to_deg(absf(err))
		if not ai_latched and err_deg > 70.0 and t >= resume_at + delay:
			ai_latched = true
		elif ai_latched and err_deg < 60.0:
			ai_latched = false
		# During the initial escape turn the same large-angle speed control is used.
		if t < resume_at and err_deg > 70.0:
			ai_latched = true
		if t < resume_at and err_deg < 60.0:
			ai_latched = false
		var ai_wants_ab := not ai_latched
		if ai_wants_ab:
			if not ai_afterburner:
				if ai_throttle < 100.0:
					ai_throttle = minf(100.0, ai_throttle + 100.0 * dt)
				else:
					ai_afterburner = true
			ai_throttle = 100.0 if ai_afterburner else ai_throttle
		else:
			if ai_afterburner:
				ai_afterburner = false
				ai_throttle = 100.0
			if ai_speed > lift_corner + 20.0:
				ai_throttle = clampf(100.0 * lift_corner / maxf(ai_speed, 1.0), 0.0, 100.0)
			elif ai_speed < lift_corner - 20.0:
				ai_wants_ab = true
				ai_afterburner = true
				ai_throttle = 100.0
			else:
				ai_throttle = 100.0
		var steer_target := signf(err) if absf(err) > 0.01 else 0.0
		ai_steer = move_toward(ai_steer, steer_target, steer_rate * dt)
		var ai_vmps := ai_speed / 3.6
		var ai_g_limit := _ai_g_limit(ai_speed, ai_max_g, lift_corner, deep_speed)
		var ai_rate := cap_rate
		if ai_vmps > 0.0001:
			ai_rate = minf(cap_rate, ai_g_limit * G / ai_vmps)
		ai_heading = wrapf(ai_heading + ai_steer * ai_rate * dt, -PI, PI)
		var ai_current_g := absf(ai_steer) * ai_rate * ai_vmps / G
		# Positions in this simulator are kilometres; speed is km/h.
		ai_pos += Vector2(cos(ai_heading), sin(ai_heading)) * ai_speed * dt / 3600.0
		var turn_mult := 1.0 + turn_c * pow(ai_current_g / maxf(ai_max_g, 0.001), 2.0)
		var ai_drag := drag_k * ai_speed * ai_speed * drag_factor * turn_mult
		var ai_thrust := (ab_acc if ai_afterburner else dry_acc * ai_throttle / 100.0)
		ai_speed = maxf(0.0, ai_speed + (ai_thrust - ai_drag) / mass_ratio * dt)
		if ai_speed > 100.0 and ai_current_g > 0.0:
			ai_pos += Vector2.ZERO
		# --- Missile update ---
		m_age += dt
		var tv := Vector2(cos(ai_heading), sin(ai_heading)) * ai_speed
		var rel := ai_pos - m_pos
		var dir := _intercept_lead_dir(rel, tv, m_speed)
		var desired_m_heading := atan2(dir.y, dir.x)
		var m_err := _wrap_angle(desired_m_heading - m_heading)
		var phase_g := m_g_dead if m_age < m_dead else m_g_norm
		var mg := minf(phase_g, _missile_g_limit(m_speed, m_g_norm, m_lift_corner))
		var m_cap_rate := m_cap
		var m_vmps := maxf(m_speed / 3.6, 0.0001)
		m_cap_rate = minf(m_cap, mg * G / m_vmps)
		var m_turn := clampf(m_err, -m_cap_rate * dt, m_cap_rate * dt)
		m_heading = wrapf(m_heading + m_turn, -PI, PI)
		var m_actual_g := absf(m_turn) / dt * m_vmps / G
		m_pos += Vector2(cos(m_heading), sin(m_heading)) * m_speed * dt / 3600.0
		var m_thrust := m_boost if m_age < m_power else 0.0
		var m_turn_factor := 1.0 + m_turn_c * pow(m_actual_g / maxf(m_g_norm, 0.001), 2.0)
		var m_drag_acc := m_drag * m_speed * m_speed * m_turn_factor
		m_speed = maxf(0.0, m_speed + (m_thrust - m_drag_acc) * dt)
		if m_speed > m_sd:
			m_exceeded = true
		if rel.length() <= fuse:
			return true
		if dir.length_squared() > 0.0 and rel.length() <= 0.001:
			return true
		if m_exceeded and m_speed <= m_sd:
			return false
		if m_age > 90.0:
			return false
	return false


## Shared escape-choice threshold as a multiple of D_escape. The AI only picks
## reverse escape when the launch distance is beyond 1.6 * D_escape (instead of
## the old 1.2x), and T_safe is simulated from that same farther starting point.
const ESCAPE_SELECTION_RATIO := 1.6


static func _escape_key(player_aircraft_id: String, player_missile_id: String, ai_aircraft_id: String, max_delay: float) -> String:
	return "%s|%s|%s|%.3f" % [player_aircraft_id, player_missile_id, ai_aircraft_id, max_delay]


## Returns {D_escape_km, T_safe_seconds}. D_escape is the max launch distance at
## which the AI can still escape an immediate full-speed head-on launch by
## reversing; T_safe is the earliest elapsed time (from warning onset) after
## which the AI may stop escaping and resume its mission, including the tier's
## maximum reaction delay. Cached per matchup.
static func get_escape_reference(player_aircraft_id: String, player_missile_id: String, ai_aircraft_id: String, max_delay: float) -> Dictionary:
	var key := _escape_key(player_aircraft_id, player_missile_id, ai_aircraft_id, max_delay)
	if CACHE.has(key):
		return CACHE[key]
	var player_cfg := GameConfig.get_aircraft(player_aircraft_id)
	var missile_cfg := GameConfig.get_missile(player_missile_id)
	var ai_cfg := GameConfig.get_aircraft(ai_aircraft_id)
	if player_cfg.is_empty() or missile_cfg.is_empty() or ai_cfg.is_empty():
		return {"D_escape_km": 8.0, "T_safe_seconds": 20.0}
	# D_escape: max distance that escapes (monotonic: close hits, far escapes).
	var lo := 0.2
	var hi := 45.0
	for i in range(11):
		var mid := (lo + hi) * 0.5
		var hit := _simulate_warning_case(mid, 9999.0, 0.0, player_cfg, missile_cfg, ai_cfg)
		if hit:
			lo = mid
		else:
			hi = mid
	var d_escape := hi
	# T_safe: worst-case reverse-escape start at the actual escape-selection
	# threshold (1.6 * D_escape). Farther start -> shorter safe escape duration.
	var d_start := maxf(d_escape * ESCAPE_SELECTION_RATIO, d_escape + 0.2)
	var a := 0.0
	var b := 80.0
	for i in range(8):
		var mid := (a + b) * 0.5
		var hit := _simulate_warning_case(d_start, mid, max_delay, player_cfg, missile_cfg, ai_cfg)
		if hit:
			a = mid
		else:
			b = mid
	var t_safe := b + max_delay
	var result := {"D_escape_km": d_escape, "T_safe_seconds": t_safe}
	CACHE[key] = result
	return result
