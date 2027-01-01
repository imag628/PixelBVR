extends SceneTree

## Official AIM-120D flight-performance tuning regression (2026-12-30):
## acceleration back to 600 km/h/s, lower drag to 1.8e-5 for more straight range,
## turn drag stays 3.0.

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("MISSILE_TUNE ", "PASS" if condition else "FAIL ", message)


## Straight, zero-turn flight at the game's 240 Hz physics step. Returns the
## 6 s powered-phase end speed and the distance flown up to self-destruction
## (500 km/h) after the speed has first exceeded 500 km/h.
func _simulate_straight(acceleration: float, drag: float, launch_speed: float) -> Dictionary:
	var v := launch_speed
	var t := 0.0
	var distance_kmh_s := 0.0
	var end_of_power_speed := 0.0
	var exceeded_500 := v > 500.0
	var step := 1.0 / 240.0
	while t < 300.0:
		var thrust := acceleration if t < 6.0 else 0.0
		v = maxf(0.0, v + (thrust - drag * v * v) * step)
		t += step
		if v > 500.0:
			exceeded_500 = true
		if end_of_power_speed == 0.0 and t >= 6.0 - 1e-9:
			end_of_power_speed = v
		if exceeded_500 and v <= 500.0:
			break
		distance_kmh_s += v * step
	return {"range_km": distance_kmh_s / 3600.0, "speed_at_6s": end_of_power_speed}


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	var official: Dictionary = GameConfig.get_official_missile("aim_120d")
	var local: Dictionary = GameConfig.get_missile("aim_120d")
	var prop: Dictionary = official.get("propulsion", {})
	var agility: Dictionary = official.get("agility", {})
	_check(absf(float(prop.get("boost_acceleration_kmh_s", 0.0)) - 600.0) < 0.0001, "official AIM-120D boost acceleration is back at 600 km/h/s")
	_check(absf(float(prop.get("drag_coeff", 0.0)) - 0.000018) < 1e-10, "official AIM-120D drag_coeff is lowered to 1.8e-5")
	_check(absf(float(agility.get("turn_drag_c", 0.0)) - 3.0) < 0.0001, "official AIM-120D turn_drag_c is 3.0")
	_check(absf(float(prop.get("power_seconds", 0.0)) - 6.0) < 0.0001 and absf(float(prop.get("self_destruct_speed_kmh", 0.0)) - 500.0) < 0.0001, "official AIM-120D power duration and self-destruct speed stay unchanged")
	_check(absf(float(agility.get("turn_g_normal", 0.0)) - 20.0) < 0.0001 and absf(float(agility.get("turn_g_deadtime", 0.0)) - 5.0) < 0.0001 and absf(float(agility.get("turn_deadtime_seconds", 0.0)) - 4.0) < 0.0001 and absf(float(agility.get("turn_rate_cap_deg_s", 0.0)) - 60.0) < 0.0001 and absf(float(agility.get("lift_corner_speed_kmh", 0.0)) - 674.3) < 0.0001, "official AIM-120D G limits, deadtime, turn-rate cap and lift corner stay unchanged")
	var local_prop: Dictionary = local.get("propulsion", {})
	var local_agility: Dictionary = local.get("agility", {})
	_check(absf(float(local_prop.get("boost_acceleration_kmh_s", 0.0)) - 519.86038542) < 0.0001 and absf(float(local_agility.get("turn_drag_c", 0.0)) - 1.0) < 0.0001, "local editable config keeps its old AIM-120D values untouched")
	var fresh: Node = (load("res://scripts/missile.gd") as GDScript).new()
	_check(absf(float(fresh.get("boost_acceleration_kmh_s")) - 600.0) < 0.0001 and absf(float(fresh.get("drag_coeff")) - 0.000018) < 1e-10 and absf(float(fresh.get("turn_drag_c")) - 3.0) < 0.0001, "Missile fallback defaults match the new official tuning")
	fresh.call("apply_config", official)
	var old_asymptote := sqrt(519.86038542 / 2.5672117798516493e-5)
	var new_asymptote := sqrt(float(prop.get("boost_acceleration_kmh_s")) / float(prop.get("drag_coeff")))
	_check(absf(new_asymptote - 5773.5) < 0.5 and new_asymptote > old_asymptote + 1200.0, "straight-line powered asymptote is ~5774 km/h (above both the ~4500 old and ~5517 previous tune)")
	var old_turn_factor := 1.0 + 1.0 * pow(20.0 / 20.0, 2.0)
	var new_turn_factor := 1.0 + float(agility.get("turn_drag_c")) * pow(20.0 / 20.0, 2.0)
	_check(new_turn_factor > old_turn_factor * 1.9 and absf(new_turn_factor - 4.0) < 0.0001, "20G turn drag multiplier rises from 2.0 to 4.0 (stronger turning energy loss)")
	var new_700 := _simulate_straight(600.0, 0.000018, 700.0)
	var new_1000 := _simulate_straight(600.0, 0.000018, 1000.0)
	var new_1500 := _simulate_straight(600.0, 0.000018, 1500.0)
	var new_static := _simulate_straight(600.0, 0.000018, 0.0)
	_check(absf(float(new_700["speed_at_6s"]) - 3651.45) < 1.0, "700 km/h launch reaches ~3651 km/h at 6 s (slower than the previous ~3922 km/h)")
	_check(absf(float(new_1500["speed_at_6s"]) - 4106.03) < 1.0, "1500 km/h launch reaches ~4106 km/h at 6 s (slower than the previous ~4292 km/h)")
	_check(absf(float(new_700["range_km"]) - 34.506) < 0.05 and absf(float(new_1000["range_km"]) - 35.650) < 0.05, "700/1000 km/h launch straight ranges rise to ~34.51/~35.65 km")
	_check(absf(float(new_1500["range_km"]) - 37.387) < 0.05 and absf(float(new_static["range_km"]) - 31.450) < 0.05, "1500 km/h/static launch straight ranges rise to ~37.39/~31.45 km")
	_check(absf(float(new_700["range_km"]) - 34.506) < 0.05 and float(new_700["range_km"]) > 29.024 + 5.0, "700 km/h launch straight range extends from ~29.02 to ~34.51 km (+19%) despite lower acceleration")
	fresh.free()
	print("MISSILE_TUNE RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
