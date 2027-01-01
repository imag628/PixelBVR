extends SceneTree

## Formal Classic 1v1 now uses the new player radar + new AI by default
## (promoted from Debug -> NEW CLASSIC). Verify both menu entry points:
## Quickstart and Solo -> 1V1 -> START.
## Run: godot --headless --fixed-fps 60 --path . --script tools/classic_new_radar_test.gd

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("CLASSIC_NEW ", "PASS " if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _wait_for_battle() -> Control:
	for _i in range(180):
		await process_frame
		if (
			current_scene != null
			and is_instance_valid(current_scene)
			and current_scene.get_node_or_null("BattleView/BattleViewport/World/PlayerFighter") != null
		):
			return current_scene as Control
	return null


func _check_new_classic_scene(scene: Control, label: String) -> void:
	var world := scene.get_node("BattleView/BattleViewport/World")
	var player := world.get_node("PlayerFighter") as Node2D
	var enemy := world.get_node("EnemyFighter") as Node2D
	var radar := world.get_node_or_null("RadarSystem")
	var ai: Node = enemy.get("ai_controller")
	_check(bool(GameConfig.new_mechanics_classic_mode), "%s: new-mechanics flag is ON" % label)
	_check(not GameConfig.radar_test_mode and not GameConfig.ai_vs_ai_mode and not GameConfig.five_v_five_mode, "%s: other special modes are OFF" % label)
	_check(scene.get_node_or_null("SquadBattleController") == null and scene.get_node_or_null("MatchResultController") != null, "%s: remains a settled 1v1, not 5v5" % label)
	_check(radar != null and radar.name == "RadarSystem" and bool(radar.get("accept_input")), "%s: player new multi-target RadarSystem is mounted with input" % label)
	_check(scene.get_node_or_null("RadarReadoutHud") != null and world.get_node_or_null("RadarMarksWorld") != null and world.get_node_or_null("RadarRwrHud") != null, "%s: new radar readout, marks and multi-source RWR are mounted" % label)
	var classic_rwr := world.get_node_or_null("RadarRwrHud")
	var classic_audio := scene.get_node_or_null("BattleAudio")
	_check(classic_rwr != null and classic_rwr.has_signal("lock_tone_peak") and classic_audio != null and classic_rwr.is_connected("lock_tone_peak", Callable(classic_audio, "_on_lock_tone_peak")), "%s: new RWR white-ring warning is wired to the legacy radar-lock audio" % label)
	_check(world.get_node("MissileManager").get("_new_radar") == radar, "%s: player missile manager launches/datalinks through the new radar" % label)
	_check(ai != null and bool(ai.get("_use_new_ai")) and ai.get("_new_radar") != null, "%s: enemy AI runs the new radar/AI path" % label)
	_check(world.get_node_or_null("AIRadarSystem_EnemyFighter") == ai.get("_new_radar") if ai != null else false, "%s: enemy AI's own RadarSystem exists in the world" % label)
	var old_lock := scene.get_node_or_null("LockHud") as CanvasItem
	var old_bearing := world.get_node_or_null("LockBearing") as CanvasItem
	var old_rwr := world.get_node_or_null("RwrHud") as CanvasItem
	_check(old_lock != null and not old_lock.visible and old_bearing != null and not old_bearing.visible and old_rwr != null and not old_rwr.visible, "%s: legacy LockHud / LockBearing / RwrHud are hidden" % label)
	var targets: Array = radar.call("get_seeker_targets") if radar != null else []
	_check(targets.size() == 1 and targets[0] == enemy and str(targets[0].get("team_id")) == "", "%s: the new radar targets the single 1v1 enemy (no extra 5v5 targets)" % label)
	_check(player.get("ai_controller") == null and not bool(player.get("ai_controlled")), "%s: the human remains manually controlled" % label)


func _run() -> void:
	var watchdog := create_timer(25.0, true, false, true)
	watchdog.timeout.connect(func() -> void:
		print("CLASSIC_NEW RESULT FAILURES: WATCHDOG TIMEOUT")
		quit(1)
	)
	GameSettings.load_settings_if_needed()
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	GameConfig.reload()
	_check(GameConfig.new_mechanics_classic_mode, "fresh GameConfig defaults Classic new radar/AI ON")
	# -------- 1) Quickstart --------
	GameConfig.five_v_five_mode = false
	var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(3)
	menu.call("_start_quickstart")
	_check(menu.get("_battle_start_pending") and bool(GameConfig.new_mechanics_classic_mode), "Quickstart selects the new-mechanics Classic path")
	var quick: Control = await _wait_for_battle()
	_check(quick != null, "Quickstart enters the real battle scene")
	if quick != null:
		_check_new_classic_scene(quick, "Quickstart")
		quick.queue_free()
		await _frames(2)
	paused = false
	# -------- 2) Solo -> 1V1 -> START --------
	GameConfig.new_mechanics_classic_mode = false  # prove START turns it back ON
	menu = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(3)
	menu.call("_enter_solo")
	await _frames(1)
	_check(str(menu.get("_solo_mode")) == "1v1", "Solo opens on 1V1")
	menu.call("_start_battle")
	_check(menu.get("_battle_start_pending") and bool(GameConfig.new_mechanics_classic_mode), "1V1 START selects the new-mechanics Classic path")
	var solo: Control = await _wait_for_battle()
	_check(solo != null, "Solo 1V1 START enters the real battle scene")
	if solo != null:
		_check_new_classic_scene(solo, "Solo1v1")
	print("CLASSIC_NEW RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
