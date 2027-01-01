extends SceneTree

## White-ring RWR audio regression (RADAR TEST, three enemy radar sources):
## once any ring is live the old radar_lock_warning.wav pulse cadence restarts;
## it keeps pulsing when all rings become steady (level-4 locks); no pulses
## after every ring disappears. Uses the exact legacy BattleAudio voice pool.
## Run: godot --headless --fixed-fps 60 --path . --script tools/rwr_audio_test.gd

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("RWR_AUDIO ", "PASS " if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run() -> void:
	var watchdog := create_timer(25.0, true, false, true)
	watchdog.timeout.connect(func() -> void:
		print("RWR_AUDIO RESULT FAILURES: WATCHDOG TIMEOUT")
		quit(1)
	)
	GameSettings.load_settings_if_needed()
	GameSettings.debug_mode = true
	GameConfig.radar_test_mode = true
	GameConfig.ai_vs_ai_mode = false
	GameConfig.five_v_five_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameSettings.touch_mode = false
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var rwr: Node2D = world.get_node_or_null("RadarRwrHud") as Node2D
	var audio := scene.get_node_or_null("BattleAudio")
	_check(rwr != null and rwr.has_signal("lock_tone_peak"), "new multi-source RWR exposes the legacy lock_tone_peak signal")
	var connected := rwr != null and audio != null and rwr.is_connected("lock_tone_peak", Callable(audio, "_on_lock_tone_peak"))
	_check(connected, "BattleAudio is connected to the new RWR's lock_tone_peak")
	var lock_players: Array = audio.get("_lock_warning_players") if audio != null else []
	_check(lock_players.size() == 2 and lock_players[0].stream == load("res://assets/audio/radar_lock_warning.wav"), "registration reuses the old 2-voice radar_lock_warning.wav pool")
	_check(audio.get("lock_warning_volume_db") == -5.915, "legacy lock warning level is unchanged")
	var pulses: Array = []
	var on_peak := func() -> void:
		pulses.append(1)
	if rwr != null:
		rwr.connect("lock_tone_peak", on_peak)
	# First pulse: old cadence fires at half a breathing period after activation.
	var frames_to_first := -1
	for i in range(100):
		await physics_frame
		if not pulses.is_empty():
			frames_to_first = i + 1
			break
	_check(frames_to_first > 0, "a white ring produces the restored warning pulse")
	if not pulses.is_empty():
		var before_periodic := pulses.size()
		await _frames(70)
		_check(pulses.size() > before_periodic, "the warning continues to pulse periodically while rings stay live")
	# Wait until every emitter has level-4 locked the player (rings steady).
	var all_steady := false
	for i in range(220):
		var rings: Array = rwr.call("get_active_rings")
		all_steady = rings.size() == 3
		for ring in rings:
			if not bool(ring.get("steady", false)):
				all_steady = false
		if all_steady:
			break
		await physics_frame
	_check(all_steady, "all three rings have become steady level-4 warnings")
	var steady_before := pulses.size()
	await _frames(70)
	_check(pulses.size() > steady_before, "steady-only white rings keep the warning pulse loop running")
	# Leave every radar's coverage. Rings go away after tolerance; no new pulses.
	player.global_position = Vector2(9000.0, 9000.0)
	for i in range(140):
		await physics_frame
		if (rwr.call("get_active_rings") as Array).is_empty():
			break
	_check((rwr.call("get_active_rings") as Array).is_empty(), "all white rings disappear after leaving radar coverage")
	pulses.clear()
	await _frames(75)
	_check(pulses.is_empty(), "no warning pulses are emitted once no white ring is lit")
	scene.queue_free()
	await _frames(2)
	print("RWR_AUDIO RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
