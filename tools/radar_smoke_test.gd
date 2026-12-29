extends SceneTree

## New player-radar regression, run in the Debug -> RADAR TEST scenario.
## godot --headless --fixed-fps 60 --path <project> --script tools/radar_smoke_test.gd

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("RADAR_SMOKE ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _new_radar_scene() -> Control:
	GameSettings.load_settings_if_needed()
	GameSettings.debug_mode = true
	GameConfig.radar_test_mode = true
	GameConfig.ai_vs_ai_mode = false
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_player_aircraft_official = false
	GameConfig.selected_ai_aircraft_official = false
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(3)
	return scene


func _snapshot_for_serial(radar: Node, serial: int) -> Dictionary:
	for snapshot in radar.call("get_snapshots"):
		if int(snapshot.get("serial", -1)) == serial:
			return snapshot
	return {}


func _key_event(keycode: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event


func _run() -> void:
	# ---------------------------------------------------------------
	# 1. RADAR TEST world: fixed player-left / 3 cruise targets-right.
	# ---------------------------------------------------------------
	var scene := await _new_radar_scene()
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var r1 := world.get_node("EnemyFighter") as Node2D
	var r2 := world.get_node("EnemyFighter2") as Node2D
	var r3 := world.get_node("EnemyFighter3") as Node2D
	var radar: Node = world.get_node_or_null("RadarSystem")
	_check(radar != null, "RADAR TEST mounts RadarSystem in the shared world")
	_check(world.get_node_or_null("RadarMarksWorld") != null, "world-space radar marks node exists")
	_check(scene.get_node_or_null("RadarReadoutHud") != null, "screen-space radar readout exists")
	var minimap := scene.get_node_or_null("Minimap")
	_check(minimap != null and minimap.get("_graded_radar") == radar, "minimap is switched to graded radar targets")
	var old_lock := scene.get_node_or_null("LockHud")
	var old_bearing := world.get_node_or_null("LockBearing")
	var old_rwr := world.get_node_or_null("RwrHud")
	_check(old_lock != null and not old_lock.visible, "legacy LockHud is hidden in RADAR TEST")
	_check(old_bearing != null and not old_bearing.visible, "legacy LockBearing is hidden in RADAR TEST")
	_check(old_rwr != null and not old_rwr.visible, "legacy single-source RwrHud is hidden in RADAR TEST")
	_check(player.ai_controller == null and not bool(player.ai_controlled), "player is manual, not AI")
	_check(r1.ai_controller == null and r2.ai_controller == null and r3.ai_controller == null, "all three right targets have no AI controller")
	_check(r1.get("straight_cruise_speed_kmh") == 700.0 and r2.get("straight_cruise_speed_kmh") == 700.0 and r3.get("straight_cruise_speed_kmh") == 700.0, "all three targets use 700 km/h straight cruise")
	_check(r1.get_node_or_null("AI") == null and r2.get_node_or_null("AI") == null and r3.get_node_or_null("AI") == null, "no AI child nodes were created on the targets")
	_check(absf(player.global_position.x - 2000.0) < 80.0 and absf(player.global_position.y - 5000.0) < 80.0, "player starts on the left at (20,50) km")
	_check(absf(r1.global_position.x - 5000.0) < 110.0 and absf(r1.global_position.y - 3200.0) < 110.0, "target 1 starts near (50,32) km")
	_check(absf(r2.global_position.x - 5600.0) < 110.0 and absf(r2.global_position.y - 5000.0) < 110.0, "target 2 starts near (56,50) km")
	_check(absf(r3.global_position.x - 4600.0) < 110.0 and absf(r3.global_position.y - 6800.0) < 110.0, "target 3 starts near (46,68) km")
	var r1_pos_before: Vector2 = r1.global_position
	await _frames(30)
	var r1_travel: float = r1.global_position.distance_to(r1_pos_before)
	var expected_travel: float = 700.0 * 100.0 / 3600.0 * 0.5
	_check(absf(r1_travel - expected_travel) < 15.0, "cruise target advances ~700 km/h straight (0.5 s)")
	var moving_direction: Vector2 = r1.global_position - r1_pos_before
	_check(moving_direction.length() > 1.0 and moving_direction.normalized().dot((player.global_position - r1.global_position).normalized()) > 0.97, "cruise target initially heads toward the player")

	# Debug view starts at left/player, includes all four aircraft and the map view.
	var debug_view := scene.get_node_or_null("DebugViewController")
	_check(debug_view != null, "debug view controller exists in RADAR TEST")
	if debug_view != null:
		_check(debug_view.call("get_view_index") == 0, "debug view defaults to the viewer index 0 (player-left view)")
		_check(debug_view.call("get_aircraft_nodes").size() == 4, "debug view knows player + three targets")
		_check(debug_view.call("get_view_count") == 5, "debug view cycles player, three targets, whole map")
	_check(GameSettings.ACTIONS.size() == 10, "key bindings include two new radar actions")
	_check(GameSettings.get_action_key("radar_cycle") == KEY_Q and GameSettings.get_action_key("radar_lock") == KEY_X, "default radar keys are Q cycle / X lock")
	_check(GameConfig.ai_vs_ai_mode == false and GameConfig.radar_test_mode == true, "RADAR TEST does not enable AI-vs-AI mode")
	_check(scene.get_node_or_null("MatchResultController") == null, "RADAR TEST has no formal mission settlement")

	# ---------------------------------------------------------------
	# 2. Initial detection only; then 2 s tracking; cursor auto-selection.
	# ---------------------------------------------------------------
	var initial_snapshots: Array = radar.call("get_snapshots")
	_check(initial_snapshots.size() == 3, "all three targets are in the radar cone at start")
	var all_level_one := true
	for snapshot in initial_snapshots:
		if int(snapshot["level"]) != 1 or bool(snapshot["tracked"]):
			all_level_one = false
	_check(all_level_one, "at ~0.5 s all three are still level 1 (not yet 2 s tracked)")
	_check(radar.call("get_cursor_target") == null, "no cursor exists while there are no tracked targets")
	# Wait until a little past the 2 s threshold from first physics tick.
	await _frames(90)
	var tracked_count := 0
	for snapshot in radar.call("get_snapshots"):
		if bool(snapshot["tracked"]):
			tracked_count += 1
	_check(tracked_count == 3, "after 2 s of margin >= 0 all three targets are tracked (level 2/3/4)")
	var cursor_before: Node2D = radar.call("get_cursor_target")
	_check(cursor_before == r2, "initial cursor picks the clockwise-first target at nose centre (R2)")
	var display: Dictionary = radar.call("get_display_snapshot")
	_check(bool(display.get("visible", false)) and int(display.get("level", 0)) == 3, "with a cursor and no fourth target, readout selection is level 3")
	_check(str(display.get("target_name", "")) == "", "level-3 readout does not expose the model name")
	var q_event := _key_event(KEY_Q)
	radar.call("_unhandled_input", q_event)
	_check(radar.call("get_cursor_target") == r3, "Q cycles the cursor clockwise: R2 -> R3")
	radar.call("_unhandled_input", _key_event(KEY_Q))
	_check(radar.call("get_cursor_target") == r1, "Q cycles the cursor clockwise: R3 -> R1")
	radar.call("_unhandled_input", _key_event(KEY_Q))
	_check(radar.call("get_cursor_target") == r2, "Q wraps the cursor clockwise back to R2")

	# ---------------------------------------------------------------
	# 3. X locks cursor, Q moves cursor without unlocking, X replaces lock,
	#    X on the locked cursor unlocks.
	# ---------------------------------------------------------------
	radar.call("_unhandled_input", _key_event(KEY_X))
	_check(radar.call("get_fourth_target") == r2, "X locks the cursor target R2 as the only fourth target")
	_check(radar.call("get_cursor_target") == r2, "cursor stays on the newly locked fourth target")
	display = radar.call("get_display_snapshot")
	_check(int(display.get("level", 0)) == 4 and str(display.get("target_name", "")) != "", "level-4 readout shows distance and model name")
	var snap_r2 := _snapshot_for_serial(radar, 2)
	_check(int(snap_r2.get("level", 0)) == 4 and bool(snap_r2.get("is_cursor", false)), "R2 snapshot is level 4 with cursor on it")
	radar.call("_unhandled_input", _key_event(KEY_Q))
	_check(radar.call("get_cursor_target") == r3, "Q can move the cursor to another tracked target while keeping the lock")
	_check(radar.call("get_fourth_target") == r2, "moving the cursor does not clear the fourth target")
	display = radar.call("get_display_snapshot")
	_check(int(display.get("level", 0)) == 4 and (display.get("position") as Vector2) == r2.global_position, "with a fourth target, readout still follows the fourth (not the cursor R3)")
	var snap_r3 := _snapshot_for_serial(radar, 3)
	_check(int(snap_r3.get("level", 0)) == 3 and bool(snap_r3.get("is_cursor", false)), "R3 is level 3 cursor; only one fourth target exists")
	radar.call("_unhandled_input", _key_event(KEY_X))
	_check(radar.call("get_fourth_target") == r3, "X on the new cursor R3 replaces the fourth target")
	var snap_r2_after := _snapshot_for_serial(radar, 2)
	_check(int(snap_r2_after.get("level", 0)) == 2, "old fourth target R2 returns to level 2 (not level 1)")
	display = radar.call("get_display_snapshot")
	_check((display.get("position") as Vector2) == r3.global_position, "readout switches to the new fourth target R3")
	radar.call("_unhandled_input", _key_event(KEY_X))
	_check(radar.call("get_fourth_target") == null, "X on a cursor sitting on the locked target actively unlocks")
	display = radar.call("get_display_snapshot")
	_check(int(display.get("level", 0)) == 3 and str(display.get("target_name", "")) == "", "after unlock the same target is level 3 and hides its model name again")
	_check(radar.call("get_cursor_target") == r3, "after active unlock the cursor remains on that target")

	# ---------------------------------------------------------------
	# 4. Quality loss for 3 s drops the tracked/cursor target to level 1.
	# ---------------------------------------------------------------
	var los_angle: float = (r3.global_position - player.global_position).angle()
	r3.rotation = los_angle + PI  # its forward is perpendicular to the line of sight
	await _frames(200)
	var snap_r3_lost := _snapshot_for_serial(radar, 3)
	_check(int(snap_r3_lost.get("level", 0)) == 1 and not bool(snap_r3_lost.get("tracked", false)), "margin < 0 for 3 s drops R3 from tracking to level 1")
	_check(radar.call("get_cursor_target") != r3, "when the cursor target drops to level 1 the cursor moves to another tracked target")
	_check(radar.call("get_cursor_target") != null, "a remaining tracked target is selected after the old cursor loses track")
	var snap_r3_display: Dictionary = radar.call("get_display_snapshot")
	_check(bool(snap_r3_display.get("visible", false)) and int(snap_r3_display.get("level", 0)) == 3, "remaining cursor target is shown at level 3")
	scene.queue_free()
	await _frames(2)

	# ---------------------------------------------------------------
	# 5. 1 s cone tolerance, then GHOST carrying the last effective level.
	# ---------------------------------------------------------------
	scene = await _new_radar_scene()
	world = scene.get_node(WORLD)
	player = world.get_node("PlayerFighter") as Node2D
	var e1 := world.get_node("EnemyFighter") as Node2D
	var e2 := world.get_node("EnemyFighter2") as Node2D
	var e3 := world.get_node("EnemyFighter3") as Node2D
	radar = world.get_node("RadarSystem")
	await _frames(130)  # include the 3-frame scene warm-up, well past 2 s of radar ticks
	_check(radar.call("get_cursor_target") == e2, "second scene: cursor is on R2 after tracking")
	radar.call("toggle_lock")
	_check(radar.call("get_fourth_target") == e2, "second scene: R2 is locked")
	player.rotation += PI  # turn around: all three leave the cone together
	await _frames(24)  # ~0.4 s outside: still inside the 1 s tolerance
	var marks: Node = world.get_node("RadarMarksWorld")
	var tri_points: PackedVector2Array = marks.call("triangle_outline_points", Vector2(100.0, 200.0), Vector2.RIGHT)
	_check(tri_points.size() == 4 and tri_points[0].is_equal_approx(tri_points[3]), "level-3 triangle outline is a closed path (hollow stroke, not filled polygon)")
	var tri_side_a := tri_points[0].distance_to(tri_points[1])
	var tri_side_b := tri_points[1].distance_to(tri_points[2])
	var tri_side_c := tri_points[2].distance_to(tri_points[0])
	_check(absf(tri_side_a - tri_side_b) < 0.001 and absf(tri_side_b - tri_side_c) < 0.001, "level-3 outline is an equilateral triangle")
	_check(absf(float(marks.get("triangle_radius_world")) - 12.0 / 3.306666667) < 0.001, "level-3 triangle circumradius is reduced from 15 to 12 reference px")
	_check(absf(float(marks.get("triangle_line_width_world")) - 2.5 / 3.306666667) < 0.001, "hollow triangle has a 2.5 reference px outline stroke")
	_check((tri_points[0] - Vector2(100.0, 200.0)).normalized().is_equal_approx(-Vector2.RIGHT), "level-3 triangle apex still points inward toward the aircraft")
	var tolerance_snapshots: Array = radar.call("get_snapshots")
	_check(tolerance_snapshots.size() == 3, "within 1 s tolerance all three targets are still valid snapshots")
	var any_ghost_in_tolerance := false
	var tolerance_markers_checked := 0
	for snapshot in tolerance_snapshots:
		if bool(snapshot["ghost"]):
			any_ghost_in_tolerance = true
		elif not bool(snapshot.get("in_cone", true)):
			var tolerance_expected := wrapf(float(snapshot["bearing_rad"]), -PI, PI)
			var tolerance_actual: float = float(marks.call("marker_radial", snapshot))
			_check(absf(tolerance_actual - tolerance_expected) < 0.0001, "tolerance marker uses actual out-of-cone bearing (serial %d)" % int(snapshot.get("serial", -1)))
			tolerance_markers_checked += 1
	_check(not any_ghost_in_tolerance, "no GHOST appears during the 1 s tolerance")
	_check(tolerance_markers_checked == 3, "all three tolerance markers outside the cone were checked")
	var locked_snap := _snapshot_for_serial(radar, 2)
	_check(int(locked_snap.get("level", 0)) == 4 and radar.call("get_fourth_target") == e2, "fourth target and its level are kept throughout tolerance")
	await _frames(48)  # total > 1 s outside
	var ghost_snapshots: Array = radar.call("get_snapshots")
	var ghost_count := 0
	for snapshot in ghost_snapshots:
		if bool(snapshot["ghost"]):
			ghost_count += 1
	_check(ghost_count == 3, "after 1 s outside all three become GHOSTs")
	_check(radar.call("get_fourth_target") == null and radar.call("get_cursor_target") == null, "GHOSTs are not valid fourth/cursor targets")
	var half_angle: float = float(radar.call("get_search_half_angle_rad"))
	var ghost_markers_checked := 0
	for snapshot in ghost_snapshots:
		if not bool(snapshot.get("ghost", false)):
			continue
		var ghost_expected := wrapf(float(snapshot["bearing_rad"]), -PI, PI)
		var ghost_actual: float = float(marks.call("marker_radial", snapshot))
		_check(absf(ghost_actual - ghost_expected) < 0.0001, "GHOST icon keeps its actual relative bearing (serial %d)" % int(snapshot.get("serial", -1)))
		_check(absf(absf(ghost_actual) - half_angle) > 0.05, "GHOST icon is not clamped to the radar cone boundary (serial %d)" % int(snapshot.get("serial", -1)))
		ghost_markers_checked += 1
	_check(ghost_markers_checked == 3, "all three GHOST marker bearings were checked")
	var ghost_r2 := _snapshot_for_serial(radar, 2)
	_check(int(ghost_r2.get("level", 0)) == 4 and bool(ghost_r2.get("is_cursor", false)), "fourth+cursor GHOST keeps last level 4 and cursor mark")
	var ghost_r1 := _snapshot_for_serial(radar, 1)
	_check(int(ghost_r1.get("level", 0)) == 2, "a tracked non-cursor GHOST keeps level 2")
	var ghost_display: Dictionary = radar.call("get_display_snapshot")
	_check(bool(ghost_display.get("visible", false)) and bool(ghost_display.get("ghost", false)) and int(ghost_display.get("level", 0)) == 4, "readout falls back to the fourth-target GHOST")
	_check(str(ghost_display.get("target_name", "")) != "", "only a last-level-4 GHOST exposes a model name")
	# Re-enter during GHOST fade: every target restarts at level 1.
	player.rotation -= PI
	await _frames(3)
	var reentered: Array = radar.call("get_snapshots")
	var all_one_again := reentered.size() == 3
	for snapshot in reentered:
		if bool(snapshot["ghost"]) or int(snapshot["level"]) != 1 or bool(snapshot["tracked"]):
			all_one_again = false
	_check(all_one_again, "re-entering the cone restarts all targets at level 1")
	# Leave again and let the whole GHOST fade window pass.
	player.rotation += PI
	await _frames(70)
	await _frames(320)
	_check(radar.call("get_snapshots").is_empty(), "GHOSTs disappear after the 5 s fade window")
	_check(not bool((radar.call("get_display_snapshot") as Dictionary).get("visible", false)), "readout hides after the last GHOST expires")
	# Chaff helper: observer inside a freshly deployed cloud sees all directions covered.
	var chaff: Node = world.get_node("ChaffField")
	var chaff_before: float = float(chaff.call("get_target_chaff_factor", player.global_position, e1.global_position))
	var deployed: bool = bool(chaff.call("try_deploy_player"))
	var chaff_after: float = float(chaff.call("get_target_chaff_factor", player.global_position, e1.global_position))
	_check(deployed and absf(chaff_before - 1.0) < 0.0001 and absf(chaff_after - 0.95) < 0.0001, "new chaff corridor helper: no cloud = 1.0, inside-cloud = 0.95 for any target direction")
	scene.queue_free()
	await _frames(2)

	GameConfig.radar_test_mode = false
	GameSettings.debug_mode = false
	print("RADAR_SMOKE RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
