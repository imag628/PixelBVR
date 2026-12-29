extends SceneTree

## Formal Classic / Quickstart player new-radar regression (2026-12-29).
## Run: godot --headless --fixed-fps 60 --path <project> --script tools/formal_radar_test.gd
##
## Covers: player RadarSystem + HUD + minimap + missile datalink wiring in a
## normal formal battle; old AI/RwrHud kept for now; Touch Mode radar buttons;
## Q/X lock and missile binding. AI VS AI must remain on the old radar until
## item 3 (AI using new radar levels) is implemented.

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("FORMAL_RADAR ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _key_event(keycode: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event


func _setup_flags(touch_on: bool, ai_vs_ai: bool = false) -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	GameSettings.debug_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.ai_vs_ai_mode = ai_vs_ai
	GameConfig.new_mechanics_classic_mode = not ai_vs_ai
	GameSettings.touch_mode = touch_on
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_player_aircraft_official = false
	GameConfig.selected_ai_aircraft_official = false


func _new_scene() -> Control:
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(5)
	return scene


func _run() -> void:
	_setup_flags(true)
	var scene: Control = await _new_scene()
	var world := scene.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var enemy := world.get_node("EnemyFighter") as Node2D
	var radar: Node = world.get_node_or_null("RadarSystem")
	var manager := world.get_node("MissileManager")
	var minimap := scene.get_node("Minimap")
	_check(radar != null and radar.has_method("toggle_lock"), "formal Classic/Quickstart mounts the player new RadarSystem")
	_check(not bool(GameConfig.radar_test_mode), "this is a formal battle, not RADAR TEST")
	_check(radar != null and manager.get("_new_radar") == radar, "formal player MissileManager uses the new RadarSystem for launch/datalink")
	_check(radar != null and minimap.get("_graded_radar") == radar, "formal minimap uses graded new-radar snapshots")
	_check(world.get_node_or_null("RadarMarksWorld") != null, "formal battle mounts world-space new-radar marks")
	_check(scene.get_node_or_null("RadarReadoutHud") != null, "formal battle mounts screen-space new-radar readout")
	var old_lock := scene.get_node_or_null("LockHud") as CanvasItem
	var old_bearing := world.get_node_or_null("LockBearing") as CanvasItem
	var old_rwr := world.get_node_or_null("RwrHud") as CanvasItem
	_check(old_lock != null and not old_lock.visible and not old_lock.is_processing(), "legacy LockHud is hidden and stopped in formal new-radar mode")
	_check(old_bearing != null and not old_bearing.visible and not old_bearing.is_processing(), "legacy LockBearing is hidden and stopped in formal new-radar mode")
	_check(old_rwr != null and not old_rwr.visible and not old_rwr.is_processing(), "legacy RwrHud is replaced in formal single-player by the new multi-source RWR")
	var new_rwr := world.get_node_or_null("RadarRwrHud")
	var enemy_ai_node: Node = enemy.get("ai_controller")
	var ai_radar: Node = enemy_ai_node.get("_new_radar") if enemy_ai_node != null else null
	_check(new_rwr != null and ai_radar != null and (new_rwr.get("_sources") as Array).size() == 1 and (new_rwr.get("_sources") as Array)[0].get("radar") == ai_radar, "formal new RWR uses the enemy AI's new RadarSystem as its warning source")
	var old_tracker := world.get_node_or_null("TargetTracker")
	_check(old_tracker != null and old_tracker.is_physics_processing(), "legacy TargetTracker remains for old AI/AI-VS-AI compatibility")
	_check(enemy.get("ai_controller") != null, "formal enemy AI controller is still attached")

	# Touch radar buttons appear in formal Classic on PC Touch Mode.
	var touch: Control = scene.get_node_or_null("TouchControls") as Control
	var rects: Dictionary = touch.call("_button_rects") if touch != null else {}
	_check(touch != null and touch.visible and bool(touch.call("_is_active")), "formal Classic with Touch Mode ON shows touch controls")
	_check(rects.has("radar_cycle") and rects.has("radar_lock"), "formal Classic Touch Mode exposes radar CYCLE/LOCK buttons")

	# Freeze both aircraft in a deterministic 8 km east-west setup with target
	# velocity along the line (radial delta-v 700 km/h > required ~21.6 km/h).
	player.set_physics_process(false)
	enemy.set_physics_process(false)
	var enemy_ai: Node = enemy.get("ai_controller")
	if enemy_ai != null:
		enemy_ai.set_physics_process(false)
	player.global_position = Vector2(3000.0, 5000.0)
	player.rotation = PI * 0.5
	player.set("speed_kmh", 700.0)
	player.set("throttle_percent", 90.0)
	enemy.global_position = Vector2(3800.0, 5000.0)
	enemy.rotation = -PI * 0.5
	enemy.set("speed_kmh", 700.0)
	enemy.set("throttle_percent", 90.0)
	await _frames(10)
	var snapshots: Array = radar.call("get_snapshots")
	_check(snapshots.size() == 1 and int(snapshots[0].get("level", 0)) == 1, "formal radar starts at level 1 with the single enemy in its cone")
	await _frames(125)
	_check(radar.call("get_cursor_target") == enemy, "after 2 s of tracking the single enemy becomes the automatic level-3 cursor")
	snapshots = radar.call("get_snapshots")
	_check(snapshots.size() == 1 and int(snapshots[0].get("level", 0)) == 3 and bool(snapshots[0].get("is_cursor", false)), "formal radar snapshot reports level-3 cursor before lock")

	# Touch LOCK toggles the fourth target in formal Classic.
	if touch != null:
		touch.call("_press_button", 72, "radar_lock")
		_check(radar.call("get_fourth_target") == enemy, "formal Touch Mode LOCK button locks the cursor target as level 4")
		touch.call("_release_all")
		touch.call("_press_button", 73, "radar_lock")
		_check(radar.call("get_fourth_target") == null, "formal Touch Mode LOCK button again unlocks it")
		touch.call("_release_all")
	# Q/X action path in formal mode: one target so Q keeps it; X locks.
	radar.call("_unhandled_input", _key_event(KEY_Q))
	_check(radar.call("get_cursor_target") == enemy, "Q keeps the cursor on the only tracked target in formal mode")
	radar.call("_unhandled_input", _key_event(KEY_X))
	snapshots = radar.call("get_snapshots")
	_check(radar.call("get_fourth_target") == enemy and snapshots.size() == 1 and int(snapshots[0].get("level", 0)) == 4, "formal X locks the target as the only level-4 target")

	# Launch a player missile: new radar binding/datalink, not the legacy tracker.
	_check(manager.call("_try_fire") == true, "formal player MissileManager accepts a launch while locked")
	var missile: Node2D = manager.get("_last_missile") as Node2D
	_check(missile != null and missile.get("_target") == enemy, "formal player missile binds to the new radar's fourth target")
	_check(missile != null and missile.get("_tracker") == radar, "formal player missile receives datalink from the new RadarSystem")

	scene.queue_free()
	await _frames(3)
	# AI VS AI is intentionally left on old radar until AI new-radar (item 3).
	_setup_flags(false, true)
	var ai_scene: Control = await _new_scene()
	var ai_world := ai_scene.get_node(WORLD)
	_check(ai_world.get_node_or_null("RadarSystem") == null, "AI VS AI remains on legacy radar (AI new-radar pending)")
	_check(ai_scene.get_node_or_null("LockHud") != null and ai_scene.get_node("LockHud").visible, "AI VS AI keeps its legacy LockHud")
	ai_scene.queue_free()
	await _frames(2)
	GameConfig.ai_vs_ai_mode = false
	GameConfig.radar_test_mode = false
	GameSettings.debug_mode = false
	GameSettings.touch_mode = false
	print("FORMAL_RADAR RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
