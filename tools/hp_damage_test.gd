extends SceneTree

## Hit-point / cannon-damage regression (2026-12-30):
## F-35A 100 HP / 15 damage; Su-35S target profile 140 HP / 25 damage.
## Damage accumulates for the entire battle (no idle recovery); zero = kill.

var failures: Array[String] = []


class DummyTarget extends Node2D:
	var alive: bool = true
	var received_damage: Array[float] = []

	func apply_cannon_hit(damage: float = 1.0) -> bool:
		received_damage.append(damage)
		alive = false
		return true


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("HP_DAMAGE ", "PASS " if condition else "FAIL ", message)


func _new_controller(config: Dictionary, alias_id: String) -> Node2D:
	GameConfig.register_runtime_aircraft_alias(alias_id, config)
	var controller: Node2D = (load("res://scripts/flight_controller.gd") as GDScript).new()
	controller.aircraft_id = alias_id
	controller.call("_apply_aircraft_config")
	return controller


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	var official: Dictionary = GameConfig.get_official_aircraft("f35a_current")
	var local: Dictionary = GameConfig.get_aircraft("f35a_current")
	_check(int(official.get("defense", {}).get("hit_points", 0)) == 100 and _near(float(official.get("cannon", {}).get("damage_per_hit", 0.0)), 15.0), "official F-35A is 100 HP / 15 cannon damage")
	_check(not (official.get("defense", {}) as Dictionary).has("cannon_max_hits") and not (official.get("defense", {}) as Dictionary).has("cannon_reset_seconds"), "official JSON removed the old hit-count and reset fields")
	_check(int(local.get("defense", {}).get("hit_points", 0)) == 100 and _near(float(local.get("cannon", {}).get("damage_per_hit", 0.0)), 15.0), "local editable copy has 100 HP / 15 damage")
	var build_path := ProjectSettings.globalize_path("res://builds/windows/config/aircraft.json")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(build_path))
	var build_aircraft: Dictionary = ((parsed as Dictionary).get("aircraft", [])[0] as Dictionary) if typeof(parsed) == TYPE_DICTIONARY else {}
	_check(int(build_aircraft.get("defense", {}).get("hit_points", 0)) == 100 and _near(float(build_aircraft.get("cannon", {}).get("damage_per_hit", 0.0)), 15.0), "builds/windows/config copy has 100 HP / 15 damage")
	_check(not (build_aircraft.get("defense", {}) as Dictionary).has("cannon_max_hits") and not (build_aircraft.get("defense", {}) as Dictionary).has("cannon_reset_seconds"), "build copy removed the old hit-count and reset fields")
	_check(ConfigEditor.AIRCRAFT_META.has("defense.hit_points") and ConfigEditor.AIRCRAFT_META.has("cannon.damage_per_hit") and not ConfigEditor.AIRCRAFT_META.has("defense.cannon_max_hits") and not ConfigEditor.AIRCRAFT_META.has("defense.cannon_reset_seconds"), "ConfigEditor exposes hit_points and damage_per_hit, and removes the old fields")

	var f35 := _new_controller(official, "_hp_test_f35a")
	_check(_near(float(f35.call("get_max_hit_points")), 100.0) and _near(float(f35.call("get_hit_points_remaining")), 100.0), "F-35A controller starts with 100/100 hit points")
	for hit in range(6):
		f35.call("apply_cannon_hit", 15.0)
	_check(bool(f35.get("alive")) and _near(float(f35.call("get_hit_points_remaining")), 10.0), "six 15-damage hits leave F-35A alive with 10 HP")
	var killed_f35 := bool(f35.call("apply_cannon_hit", 15.0))
	_check(killed_f35 and not bool(f35.get("alive")) and _near(float(f35.call("get_hit_points_remaining")), 0.0), "seventh 15-damage hit destroys F-35A (ceil(100/15)=7)")

	var su35_profile: Dictionary = GameConfig.get_official_aircraft("su35s")
	_check(int(su35_profile.get("defense", {}).get("hit_points", 0)) == 140 and _near(float(su35_profile.get("cannon", {}).get("damage_per_hit", 0.0)), 25.0), "official Su-35S is 140 HP / 25 cannon damage")
	var f35_target := _new_controller(official, "_hp_test_f35a_target")
	for hit in range(3):
		f35_target.call("apply_cannon_hit", 25.0)
	_check(bool(f35_target.get("alive")) and _near(float(f35_target.call("get_hit_points_remaining")), 25.0), "three 25-damage hits leave 100-HP target alive with 25 HP")
	_check(bool(f35_target.call("apply_cannon_hit", 25.0)) and not bool(f35_target.get("alive")), "fourth 25-damage hit destroys 100-HP target (ceil(100/25)=4)")

	var su35_target := _new_controller(su35_profile, "_hp_test_su35_target")
	_check(_near(float(su35_target.call("get_max_hit_points")), 140.0), "140-HP profile loads into the controller")
	for hit in range(9):
		su35_target.call("apply_cannon_hit", 15.0)
	_check(bool(su35_target.get("alive")) and _near(float(su35_target.call("get_hit_points_remaining")), 5.0), "nine F-35A hits (135 damage) leave a 140-HP target alive with 5 HP")
	_check(bool(su35_target.call("apply_cannon_hit", 15.0)) and not bool(su35_target.get("alive")) and _near(float(su35_target.call("get_hit_points_remaining")), 0.0), "tenth F-35A hit destroys a 140-HP target (ceil(140/15)=10; overkill clamps to zero)")

	var fresh_su35 := _new_controller(su35_profile, "_hp_test_su35_gun")
	for hit in range(5):
		fresh_su35.call("apply_cannon_hit", 25.0)
	_check(bool(fresh_su35.get("alive")) and _near(float(fresh_su35.call("get_hit_points_remaining")), 15.0), "five 25-damage hits leave a 140-HP target alive with 15 HP")
	_check(bool(fresh_su35.call("apply_cannon_hit", 25.0)) and not bool(fresh_su35.get("alive")) and _near(float(fresh_su35.call("get_hit_points_remaining")), 0.0), "sixth 25-damage hit destroys a 140-HP target (ceil(140/25)=6)")

	# No auto-recovery: 10 seconds of simulation without further hits must not heal.
	var persistent := _new_controller(official, "_hp_test_no_regen")
	persistent.global_position = Vector2(5000.0, 5000.0)
	persistent.set("speed_kmh", 700.0)
	persistent.call("apply_cannon_hit", 15.0)
	for _frame in range(600):
		persistent.call("_physics_process", 1.0 / 60.0)
	_check(bool(persistent.get("alive")) and _near(float(persistent.call("get_hit_points_remaining")), 85.0), "10 seconds after a 15-damage hit, F-35A remains at 85 HP (no idle recovery)")

	# Managers must load and forward the attacker's damage, not a hard-coded value.
	var player_cannon: Node2D = (load("res://scripts/cannon_manager.gd") as GDScript).new()
	_check(_near(float(player_cannon.get("damage_per_hit")), 15.0), "CannonManager fallback damage_per_hit matches official F-35A (15)")
	player_cannon.aircraft_id = "f35a_current"
	player_cannon.call("_apply_aircraft_config")
	_check(_near(float(player_cannon.get("damage_per_hit")), 15.0), "CannonManager loads damage_per_hit=15 from F-35A config")
	var target := DummyTarget.new()
	player_cannon.set("_enemy", target)
	var player_bullets: Array[Dictionary] = [{"position": Vector2.ZERO, "velocity": Vector2.ZERO, "age": 0.0, "lifetime": 1.0}]
	player_cannon.set("_bullets", player_bullets)
	player_cannon.call("_update_bullets", 0.01)
	_check(target.received_damage.size() == 1 and _near(target.received_damage[0], 15.0), "player CannonManager forwards its configured damage_per_hit=15 to apply_cannon_hit")
	player_cannon.free()
	target.free()

	var enemy_cannon: Node2D = (load("res://scripts/enemy_cannon_manager.gd") as GDScript).new()
	_check(_near(float(enemy_cannon.get("damage_per_hit")), 15.0), "EnemyCannonManager fallback damage_per_hit matches official F-35A (15)")
	var victim := DummyTarget.new()
	enemy_cannon.set("_player", victim)
	var enemy_bullets: Array[Dictionary] = [{"position": Vector2.ZERO, "velocity": Vector2.ZERO, "age": 0.0, "lifetime": 1.0}]
	enemy_cannon.set("_bullets", enemy_bullets)
	enemy_cannon.call("_update_bullets", 0.01)
	_check(victim.received_damage.size() == 1 and _near(victim.received_damage[0], 15.0), "EnemyCannonManager forwards its configured damage_per_hit=15 to apply_cannon_hit")
	enemy_cannon.free()
	victim.free()

	f35.free()
	f35_target.free()
	su35_target.free()
	fresh_su35.free()
	persistent.free()
	print("HP_DAMAGE RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.001
