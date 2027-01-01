extends SceneTree

## New multi-source RWR regression (RADAR TEST only).
## Run: godot --headless --fixed-fps 60 --path <project> --script tools/radar_rwr_test.gd

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("RADAR_RWR ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _ring_for_emitter(rings: Array, emitter: Node2D) -> Dictionary:
	for ring in rings:
		if ring.get("emitter") == emitter:
			return ring
	return {}


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameSettings.debug_mode = true
	GameConfig.radar_test_mode = true
	GameConfig.ai_vs_ai_mode = false
	GameSettings.touch_mode = false
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_player_aircraft_official = false
	GameConfig.selected_ai_aircraft_official = false
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var rwr: Node2D = world.get_node_or_null("RadarRwrHud") as Node2D
	_check(rwr != null, "RADAR TEST mounts the new multi-source RadarRwrHud")
	var old_rwr := world.get_node_or_null("RwrHud") as CanvasItem
	_check(old_rwr != null and not old_rwr.visible, "legacy single-source RwrHud remains hidden in RADAR TEST")
	if rwr == null:
		_finish()
		return
	_check(absf(float(rwr.get("sector_half_angle_deg")) - 10.0) < 0.001, "new RWR white-ring half-angle is reduced to 10 degrees")
	var emitters: Array[Node2D] = []
	for name in ["EnemyFighter", "EnemyFighter2", "EnemyFighter3"]:
		var e := world.get_node_or_null(name) as Node2D
		if e != null:
			emitters.append(e)
	_check(emitters.size() == 3, "RADAR TEST has three enemy radar emitters")
	var rings: Array = rwr.call("get_active_rings")
	_check(rings.size() == 3, "each of the three enemy radars that discovered the player contributes an independent ring")
	var initial_breath := float(rwr.call("get_breath_alpha"))
	_check(initial_breath >= float(rwr.get("min_brightness")) - 0.0001 and initial_breath <= 1.0 + 0.0001, "breathing RWR alpha starts inside 25%-100% range")
	var all_breathing := true
	var all_bearings_ok := true
	for e in emitters:
		var ring := _ring_for_emitter(rings, e)
		if ring.is_empty() or bool(ring["steady"]):
			all_breathing = false
		if ring.is_empty():
			all_bearings_ok = false
		else:
			var expected := (e.global_position - player.global_position).angle()
			if absf(wrapf(float(ring["bearing"]) - expected, -PI, PI)) > 0.001:
				all_bearings_ok = false
	_check(all_breathing, "before enemy level-4 locks all three rings breathe (not steady)")
	_check(all_bearings_ok, "each ring points at its own enemy radar's actual world bearing")
	var battle_audio := scene.get_node_or_null("BattleAudio")
	_check(rwr.has_signal("lock_tone_peak") and battle_audio != null and rwr.is_connected("lock_tone_peak", Callable(battle_audio, "_on_lock_tone_peak")), "new RWR emits the old lock_tone_peak and BattleAudio plays it through the legacy radar-lock warning pool")
	await _frames(30)
	var later_breath := float(rwr.call("get_breath_alpha"))
	_check(absf(later_breath - initial_breath) > 0.15, "breathing brightness changes over time (0.5 s phase step)")
	# While the player rotates, every ring remains (no legacy front-hemisphere filter).
	var saved_rotation := player.rotation
	player.rotation += PI
	await _frames(3)
	_check((rwr.call("get_active_rings") as Array).size() == 3, "new multi-source rings are all-aspect (player facing away does not hide them)")
	player.rotation = saved_rotation
	await _frames(3)
	# After 2 s continuous tracking, each test emitter auto-locks level 4.
	await _frames(95)
	rings = rwr.call("get_active_rings")
	_check(rings.size() == 3, "all three rings remain after the emitters finish tracking")
	var all_steady := rings.size() == 3
	for ring in rings:
		if not bool(ring.get("steady", false)) or int(ring.get("level", 0)) != 4:
			all_steady = false
	_check(all_steady, "each enemy radar that locks the player at level 4 turns its own ring steady")
	var any_breathing := false
	for ring in rings:
		if not bool(ring.get("steady", false)):
			any_breathing = true
	_check(not any_breathing and float(rwr.call("get_breath_alpha")) == 0.0, "all-steady ring set has no breathing modulation")
	# Leave all enemy radar coverage: tolerance keeps rings, then GHOST removes them.
	var saved_global := player.global_position
	player.global_position = Vector2(9000.0, 9000.0)
	await _frames(24)
	_check((rwr.call("get_active_rings") as Array).size() == 3, "within the 1 s radar exit tolerance all three rings remain")
	await _frames(48)
	_check((rwr.call("get_active_rings") as Array).is_empty(), "after leaving coverage >1 s all rings disappear (GHOST is not a live warning)")
	# Re-enter coverage: entries restart at level 1 and breathe again.
	player.global_position = saved_global
	await _frames(12)
	rings = rwr.call("get_active_rings")
	var all_breathing_again := rings.size() == 3
	for ring in rings:
		if bool(ring.get("steady", false)) or int(ring.get("level", 0)) != 1:
			all_breathing_again = false
	_check(all_breathing_again, "re-entering coverage creates three level-1 breathing rings again")
	scene.queue_free()
	await _frames(2)
	_finish()


func _finish() -> void:
	GameConfig.radar_test_mode = false
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("RADAR_RWR RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
