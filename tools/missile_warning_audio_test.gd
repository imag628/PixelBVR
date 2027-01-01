extends SceneTree

## Red-warning audio regression (5v5, where several red missile managers feed
## the new RWR instead of the legacy EnemyMissileManager):
## any active-radar threat lights the red wedge and starts the original looping
## missile_warning_loop.wav; the loop remains while another threat exists and
## stops immediately when the last red threat disappears.
## Run: godot --headless --fixed-fps 60 --path . --script tools/missile_warning_audio_test.gd

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


class FakeThreat extends Node2D:
	var alive: bool = true

	func is_active_radar_threat() -> bool:
		return true


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("MISSILE_AUDIO ", "PASS " if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run() -> void:
	var watchdog := create_timer(25.0, true, false, true)
	watchdog.timeout.connect(func() -> void:
		print("MISSILE_AUDIO RESULT FAILURES: WATCHDOG TIMEOUT")
		quit(1)
	)
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.ai_vs_ai_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameConfig.five_v_five_mode = true
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(3)
	var controller: Node = scene.get_node("SquadBattleController")
	# Freeze AI/controller launches so only the two test threats can create red warnings.
	controller.set_process(false)
	controller.set_physics_process(false)
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var rwr: Node2D = world.get_node("RadarRwrHud") as Node2D
	var audio := scene.get_node("BattleAudio")
	var red_managers: Array = controller.get("_red_missile_managers")
	_check(red_managers.size() >= 2, "5v5 has multiple red missile managers feeding the player's RWR")
	var legacy: Node = audio.get("_enemy_missiles")
	var legacy_clear := legacy != null and (legacy.call("get_active_radar_threats") as Array).is_empty()
	_check(legacy_clear, "legacy EnemyMissileManager is empty here, so the old polling path cannot drive this test")
	_check(rwr != null and rwr.has_method("has_active_missile_warning") and not bool(rwr.call("has_active_missile_warning")), "new RWR starts with no red missile warning")
	var warning_player: AudioStreamPlayer = audio.get("_missile_warning_player")
	_check(warning_player != null and warning_player.stream == load("res://assets/audio/missile_warning_loop.wav") and audio.get("missile_warning_volume_db") == -4.172, "red warning uses the original missile_warning_loop.wav at the original level")
	_check(not warning_player.playing, "missile warning loop is silent before any threat")
	var fake_a := FakeThreat.new()
	fake_a.position = player.global_position + Vector2(1600.0, 0.0)
	world.add_child(fake_a)
	(red_managers[0].get("_missiles") as Array).append(fake_a)
	var fake_b := FakeThreat.new()
	fake_b.position = player.global_position + Vector2(0.0, 1800.0)
	world.add_child(fake_b)
	(red_managers[1].get("_missiles") as Array).append(fake_b)
	await _frames(2)
	var red_threats: Array = rwr.call("get_active_missile_warnings")
	_check(red_threats.size() == 2 and bool(rwr.call("has_active_missile_warning")), "threats from two different red managers both light red warnings")
	_check(warning_player.playing, "new RWR red warning starts the looping missile warning audio")
	(red_managers[0].get("_missiles") as Array).erase(fake_a)
	fake_a.queue_free()
	await _frames(2)
	_check(bool(rwr.call("has_active_missile_warning")) and (rwr.call("get_active_missile_warnings") as Array).size() == 1, "one remaining red threat keeps the red warning lit")
	_check(warning_player.playing, "one remaining red threat keeps the same loop voice playing")
	(red_managers[1].get("_missiles") as Array).erase(fake_b)
	fake_b.queue_free()
	await _frames(2)
	_check(not bool(rwr.call("has_active_missile_warning")) and (rwr.call("get_active_missile_warnings") as Array).is_empty(), "all red warnings disappear after the last threat is removed")
	_check(not warning_player.playing, "missile warning loop stops immediately when the last red threat disappears")
	scene.queue_free()
	await _frames(2)
	print("MISSILE_AUDIO RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
