extends SceneTree

## Supersonic wave-drag model regression (2026-12-30):
## The critical speed is a global 1250 km/h; only C is per-aircraft. F-35A
## officially enables C=0.25; nominal dry, clean-AB and full-load AB top
## speeds remain 1100/1500/1400. Local/build copies keep C=0.

const DT := 1.0 / 240.0
const TARGETS := {"dry_top": 1100.0, "ab_top": 1500.0, "full_load_top": 1400.0}

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("WAVE_DRAG ", "PASS " if condition else "FAIL ", message)


func _near(a: float, b: float, tolerance: float = 0.001) -> bool:
	return absf(a - b) <= tolerance


func _new_controller(config: Dictionary, alias_id: String) -> Node2D:
	GameConfig.register_runtime_aircraft_alias(alias_id, config)
	var controller: Node2D = (load("res://scripts/flight_controller.gd") as GDScript).new()
	controller.aircraft_id = alias_id
	controller.call("_apply_aircraft_config")
	controller.debug_loadout_hotkeys = false
	return controller


func _advance(controller: Node2D, start_speed: float, seconds: float, afterburner_on: bool, throttle: float, missiles: int, dt: float = DT) -> float:
	controller.speed_kmh = start_speed
	controller.afterburner = afterburner_on
	controller.throttle_percent = throttle
	controller.missile_count = missiles
	controller.current_g = 0.0
	var steps := int(round(seconds / dt))
	for _i in steps:
		controller.call("_update_speed", dt)
	return float(controller.speed_kmh)


func _time_to_reach(controller: Node2D, start_speed: float, target_speed: float, afterburner_on: bool, throttle: float, missiles: int) -> float:
	controller.speed_kmh = start_speed
	controller.afterburner = afterburner_on
	controller.throttle_percent = throttle
	controller.missile_count = missiles
	controller.current_g = 0.0
	var elapsed := 0.0
	while elapsed < 180.0:
		controller.call("_update_speed", DT)
		elapsed += DT
		if float(controller.speed_kmh) >= target_speed:
			return elapsed
	return -1.0


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	var official: Dictionary = GameConfig.get_official_aircraft("f35a_current")
	var local: Dictionary = GameConfig.get_aircraft("f35a_current")
	var official_flight: Dictionary = official.get("flight", {})
	var local_flight: Dictionary = local.get("flight", {})
	_check(_near(GameConfig.SUPERSONIC_DRAG_START_KMH, 1250.0), "supersonic wave-drag start speed is the global constant 1250 km/h")
	_check(not official_flight.has("wave_drag_start_kmh") and not local_flight.has("wave_drag_start_kmh"), "aircraft JSON no longer contains the per-aircraft wave_drag_start_kmh field")
	_check(_near(float(official_flight.get("wave_drag_coeff", 0.0)), 0.25), "official F-35A wave-drag coefficient is 0.25")
	_check(_near(float(official_flight.get("empty_ab_acceleration_kmh_s", 0.0)), 52.0), "official F-35A keeps empty afterburner acceleration at 52 km/h/s")
	_check(_near(float(official_flight.get("dry_top_speed_kmh", 0.0)), 1100.0) and _near(float(official_flight.get("ab_top_speed_kmh", 0.0)), 1500.0) and _near(float(official.get("loadout", {}).get("full_load_ab_top_speed_kmh", 0.0)), 1400.0), "F-35A nominal dry / clean-AB / full-load AB top speeds remain 1100 / 1500 / 1400 km/h")
	_check(_near(float(local_flight.get("wave_drag_coeff", -1.0)), 0.0) and _near(float(local_flight.get("empty_ab_acceleration_kmh_s", 0.0)), 47.63375), "local editable F-35A keeps its old 47.63375 acceleration and disables wave drag (0)")
	var build_path := ProjectSettings.globalize_path("res://builds/windows/config/aircraft.json")
	var build_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(build_path))
	var build_flight: Dictionary = {}
	if typeof(build_doc) == TYPE_DICTIONARY:
		build_flight = ((build_doc as Dictionary).get("aircraft", [])[0] as Dictionary).get("flight", {})
	_check(not build_flight.has("wave_drag_start_kmh") and _near(float(build_flight.get("wave_drag_coeff", -1.0)), 0.0) and _near(float(build_flight.get("empty_ab_acceleration_kmh_s", 0.0)), 55.0), "builds/windows/config F-35A keeps its old 55.0 acceleration, disables wave drag (0), and has no start-speed field")
	_check(not ConfigEditor.AIRCRAFT_META.has("flight.wave_drag_start_kmh") and ConfigEditor.AIRCRAFT_META.has("flight.wave_drag_coeff"), "ConfigEditor exposes only the per-aircraft wave-drag coefficient")

	var official_controller := _new_controller(official, "_wave_test_official_f35a")
	_check(_near(float(official_controller.get("wave_drag_coeff")), 0.25), "FlightController loads wave_drag_coeff from aircraft JSON")
	var multiplier_checks := [
		[1200.0, 1.0], [1250.0, 1.0], [1300.0, 1.0204], [1400.0, 1.0636], [1500.0, 1.11],
	]
	for pair in multiplier_checks:
		var got := float(official_controller.call("_wave_drag_multiplier", pair[0]))
		_check(_near(got, pair[1]), "wave multiplier at %.0f km/h is %.4f" % [pair[0], pair[1]])
	_check(_near(float(official_controller.call("_wave_drag_multiplier", 1800.0)), 1.0 + 0.25 * (pow(1800.0 / 1250.0, 2.0) - 1.0)), "wave drag keeps rising quadratically above the global 1250 km/h start speed")

	var clean_ab_top := _advance(official_controller, 1000.0, 220.0, true, 100.0, 0, 1.0 / 60.0)
	var dry_top := _advance(official_controller, 950.0, 220.0, false, 100.0, 0, 1.0 / 60.0)
	var full_load_ab_top := _advance(official_controller, 1200.0, 220.0, true, 100.0, 6, 1.0 / 60.0)
	_check(_near(clean_ab_top, TARGETS["ab_top"], 1.0), "calibrated clean AB top speed settles at ~1500 km/h (got %.2f)" % clean_ab_top)
	_check(_near(dry_top, TARGETS["dry_top"], 1.0), "calibrated dry top speed settles at ~1100 km/h (got %.2f)" % dry_top)
	_check(_near(full_load_ab_top, TARGETS["full_load_top"], 1.0), "calibrated full-load AB top speed settles at ~1400 km/h (got %.2f)" % full_load_ab_top)

	var t_clean_1000 := _time_to_reach(official_controller, 600.0, 1000.0, true, 100.0, 0)
	var t_clean_1300 := _time_to_reach(official_controller, 600.0, 1300.0, true, 100.0, 0)
	var t_dry_1000 := _time_to_reach(official_controller, 700.0, 1000.0, false, 90.0, 0)
	var t_full_load_1300 := _time_to_reach(official_controller, 1000.0, 1300.0, true, 100.0, 6)
	_check(_near(t_clean_1000, 10.53, 0.05), "clean AB 600->1000 km/h is ~10.53 s (got %.2f s)" % t_clean_1000)
	_check(_near(t_clean_1300, 23.31, 0.05), "clean AB 600->1300 km/h is ~23.31 s (got %.2f s)" % t_clean_1300)
	_check(_near(t_dry_1000, 51.18, 0.08), "90%% dry 700->1000 km/h is ~51.18 s after recalibration (got %.2f s)" % t_dry_1000)
	_check(_near(t_full_load_1300, 19.18, 0.05), "full-load AB 1000->1300 km/h is ~19.18 s after recalibration (got %.2f s; old model ~22.27 s)" % t_full_load_1300)

	# Passing wave coefficient 0 must reduce exactly to the old model.
	var legacy_controller := _new_controller(local, "_wave_test_local_f35a")
	var legacy_multiplier := float(legacy_controller.call("_wave_drag_multiplier", 1500.0))
	_check(_near(legacy_multiplier, 1.0), "wave coefficient 0 leaves the drag multiplier at 1.0 above the 1250 km/h threshold")
	var legacy_ab_top := _advance(legacy_controller, 1000.0, 220.0, true, 100.0, 0, 1.0 / 60.0)
	var legacy_dry_top := _advance(legacy_controller, 950.0, 220.0, false, 100.0, 0, 1.0 / 60.0)
	var legacy_full_top := _advance(legacy_controller, 1200.0, 220.0, true, 100.0, 6, 1.0 / 60.0)
	_check(_near(legacy_ab_top, 1500.0, 1.0) and _near(legacy_dry_top, 1100.0, 1.0) and _near(legacy_full_top, 1400.0, 1.0), "wave coefficient 0 preserves the legacy 1500/1100/1400 top speeds")

	official_controller.free()
	legacy_controller.free()
	print("WAVE_DRAG RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
