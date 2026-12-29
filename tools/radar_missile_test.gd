extends SceneTree

## New-radar missile binding / multi-target datalink regression.
## Run: godot --headless --fixed-fps 60 --path <project> --script tools/radar_missile_test.gd

const WORLD := "BattleView/BattleViewport/World/"
const MODE_DATALINK := 0
const MODE_STRAIGHT_SEARCH := 1
const MODE_INERTIAL_SEARCH := 2
const MODE_ACTIVE_TRACK := 3
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("RADAR_MISSILE ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _new_scene() -> Control:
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
	await _frames(4)
	return scene


func _fire(manager: Node) -> Node2D:
	var before: Array = manager.call("get_alive_missiles").duplicate()
	var fired: bool = bool(manager.call("_try_fire"))
	_check(fired, "MissileManager accepts a direct test launch")
	if not fired:
		return null
	var alive: Array = manager.call("get_alive_missiles")
	for missile in alive:
		if not before.has(missile):
			return missile as Node2D
	return null


func _wait_frames_until(predicate: Callable, max_frames: int) -> int:
	for frame in range(max_frames):
		if bool(predicate.call()):
			return frame
		await physics_frame
	return max_frames


func _run() -> void:
	GameSettings.load_settings_if_needed()
	var forward := Vector2.RIGHT

	# ---------------------------------------------------------------
	# A. Bind to current fourth; switching the fourth to another target
	#    keeps the first missile's datalink; fire a second bound missile.
	# ---------------------------------------------------------------
	GameSettings.debug_mode = true
	GameConfig.radar_test_mode = true
	var scene: Control = await _new_scene()
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var e2 := world.get_node("EnemyFighter2") as Node2D
	var e3 := world.get_node("EnemyFighter3") as Node2D
	var radar: Node = world.get_node("RadarSystem")
	var manager: Node = world.get_node("MissileManager")
	await _frames(130)  # 2 s quality tracking time (plus scene warm-up)
	_check(radar.call("get_cursor_target") == e2, "A: cursor is on R2 after tracking")
	radar.call("toggle_lock")
	_check(radar.call("get_fourth_target") == e2, "A: R2 is the current fourth target")
	var missile_a := _fire(manager)
	_check(missile_a != null, "A: first missile exists")
	if missile_a != null:
		_check(missile_a.get("_tracker") == radar, "A: missile uses the new RadarSystem as datalink source")
		_check(missile_a.get("_target") == e2, "A: first missile binds to current fourth R2 at launch")
		_check(int(missile_a.get("mode")) == MODE_DATALINK, "A: first missile starts in DATALINK")
	await _frames(2)
	radar.call("cycle_cursor")
	var cursor_after_cycle: Node2D = radar.call("get_cursor_target")
	_check(cursor_after_cycle != null and cursor_after_cycle != e2, "A: Q/cursor moves to another tracked target")
	radar.call("toggle_lock")
	var fourth_b: Node2D = radar.call("get_fourth_target")
	_check(fourth_b != null and fourth_b != e2 and fourth_b == cursor_after_cycle, "A: locking the new cursor makes it the new fourth")
	_check(radar.call("is_datalink_available_for", e2), "A: R2 remains tracked after being replaced as fourth, so its datalink is still available")
	await _frames(3)
	if missile_a != null:
		_check(missile_a.get("_target") == e2 and int(missile_a.get("mode")) == MODE_DATALINK, "A: first missile keeps DATALINK to R2 after the carrier switches fourth to another target")
	var missile_b := _fire(manager)
	_check(missile_b != null and missile_b != missile_a, "A: second missile exists and is a distinct missile")
	if missile_b != null:
		_check(missile_b.get("_target") == fourth_b, "A: second missile binds to the new current fourth")
		_check(int(missile_b.get("mode")) == MODE_DATALINK, "A: second missile starts in DATALINK")
		_check(missile_a == null or missile_b.get("_target") != missile_a.get("_target"), "A: two in-flight missiles are bound to two different targets (multi-missile/multi-target)")
	_check(int(manager.call("get_alive_missiles").size()) >= 2, "A: both missiles are simultaneously alive in the manager")

	# Datalink breaks after target leaves coverage >1 s; both enter inertial
	# search since neither target is inside the missile's own 12 km envelope.
	player.rotation += PI
	await _frames(75)
	_check(not radar.call("is_datalink_available_for", e2) and not radar.call("is_datalink_available_for", fourth_b), "A: after leaving coverage >1 s the bound targets are GHOST/no longer datalink-capable")
	if missile_a != null:
		_check(int(missile_a.get("mode")) == MODE_INERTIAL_SEARCH, "A: first missile leaves DATALINK for INERTIAL_SEARCH when its datalink breaks")
	if missile_b != null:
		_check(int(missile_b.get("mode")) == MODE_INERTIAL_SEARCH, "A: second missile independently leaves DATALINK for INERTIAL_SEARCH")
	# Re-enter coverage and let both targets become tracked again: carrier
	# datalink is available again, but the missiles must NOT re-link.
	player.rotation -= PI
	await _frames(135)
	_check(radar.call("is_datalink_available_for", e2) and radar.call("is_datalink_available_for", fourth_b), "A: re-entering and re-tracking restores radar datalink capability for both targets")
	if missile_a != null:
		_check(int(missile_a.get("mode")) != MODE_DATALINK, "A: first missile does not rejoin carrier datalink after re-tracking (no-relink rule)")
	if missile_b != null:
		_check(int(missile_b.get("mode")) != MODE_DATALINK, "A: second missile does not rejoin carrier datalink after re-tracking (no-relink rule)")
	scene.queue_free()
	await _frames(2)

	# ---------------------------------------------------------------
	# B. No fourth target: launch unbound/straight, then the missile's own
	#    seeker autonomously acquires a live target in its +/-15 deg/12 km.
	# ---------------------------------------------------------------
	scene = await _new_scene()
	world = scene.get_node(WORLD)
	player = world.get_node("PlayerFighter") as Node2D
	e2 = world.get_node("EnemyFighter2") as Node2D
	radar = world.get_node("RadarSystem")
	manager = world.get_node("MissileManager")
	_check(radar.call("get_fourth_target") == null, "B: fresh scene has no fourth target")
	var missile_c := _fire(manager)
	_check(missile_c != null, "B: unbound straight-search missile exists")
	if missile_c != null:
		_check(missile_c.get("_target") == null, "B: no fourth target => launch is unbound")
		_check(int(missile_c.get("mode")) == MODE_STRAIGHT_SEARCH, "B: no fourth target => missile starts in STRAIGHT_SEARCH")
		forward = Vector2.UP.rotated(player.global_rotation)
		e2.global_position = player.global_position + forward * 500.0  # 5 km directly ahead
		await _frames(3)
		_check(missile_c.get("_target") == e2, "B: unbound missile's seeker acquires R2 when it enters the search envelope")
		_check(int(missile_c.get("mode")) == MODE_ACTIVE_TRACK, "B: autonomous first acquisition moves the missile to ACTIVE_TRACK")
	scene.queue_free()
	await _frames(2)

	# ---------------------------------------------------------------
	# C. End-to-end hit: datalink missile enters its own active envelope and
	#    destroys the bound target at close range.
	# ---------------------------------------------------------------
	scene = await _new_scene()
	world = scene.get_node(WORLD)
	player = world.get_node("PlayerFighter") as Node2D
	e2 = world.get_node("EnemyFighter2") as Node2D
	radar = world.get_node("RadarSystem")
	manager = world.get_node("MissileManager")
	await _frames(130)  # let R2 become tracked/current cursor before locking
	radar.call("toggle_lock")
	_check(radar.call("get_fourth_target") == e2, "C: R2 is the current fourth target before launch")
	forward = Vector2.UP.rotated(player.global_rotation)
	e2.global_position = player.global_position + forward * 800.0  # 8 km ahead, still in radar coverage
	await _frames(3)
	var missile_hit := _fire(manager)
	_check(missile_hit != null, "C: hit-test missile exists")
	if missile_hit != null:
		await _frames(3)
		_check(int(missile_hit.get("mode")) == MODE_ACTIVE_TRACK, "C: datalink missile switches to ACTIVE_TRACK inside its own +/-45 deg / 12 km envelope")
		var killed_frame := await _wait_frames_until(func(): return not bool(e2.get("alive")), 1200)
		_check(not bool(e2.get("alive")), "C: missile proximity fuse destroys the bound target R2 (frame %d)" % killed_frame)
		await _frames(3)
		_check(manager.call("get_alive_missiles").is_empty(), "C: finished missile is removed from the manager after the hit")
	scene.queue_free()
	await _frames(2)

	GameConfig.radar_test_mode = false
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("RADAR_MISSILE RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
