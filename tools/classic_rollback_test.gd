extends SceneTree

## Classic rollback + experimental Debug -> NEW CLASSIC mode regression.

const WORLD := "BattleView/BattleViewport/World/"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("CLASSIC_ROLLBACK ", "PASS" if condition else "FAIL ", message)


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _new_scene() -> Control:
	var scene: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(6)
	return scene


func _set_base_flags() -> void:
	GameSettings.load_settings_if_needed()
	GameConfig.reload()
	GameSettings.debug_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.ai_vs_ai_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameSettings.touch_mode = false
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_player_aircraft_official = false
	GameConfig.selected_ai_aircraft_official = false


func _run() -> void:
	_set_base_flags()
	var classic: Control = await _new_scene()
	var world := classic.get_node(WORLD)
	var player := world.get_node("PlayerFighter") as Node2D
	var enemy := world.get_node("EnemyFighter") as Node2D
	var ai: Node = enemy.get("ai_controller")
	_check(GameConfig.new_mechanics_classic_mode == false, "default Classic/Quickstart keeps the experimental new-mechanics flag OFF")
	_check(world.get_node_or_null("RadarSystem") == null, "default Classic does not mount the player new RadarSystem")
	_check(world.get_node_or_null("RadarMarksWorld") == null and world.get_node_or_null("RadarRwrHud") == null, "default Classic has no new radar HUD/RWR nodes")
	_check(world.get_node_or_null("AIRadarSystem_EnemyFighter") == null, "default Classic enemy AI does not create an AI RadarSystem")
	_check(ai.get("_new_radar") == null and bool(ai.get("_use_new_ai")) == false, "default Classic EnemyAI runs the legacy single-target radar path")
	_check(world.get_node("MissileManager").get("_new_radar") == null and world.get_node("EnemyMissileManager").get("_new_radar") == null, "default Classic player and enemy missile managers keep the legacy tracker")
	var old_lock := classic.get_node_or_null("LockHud") as CanvasItem
	var old_rwr := world.get_node_or_null("RwrHud") as CanvasItem
	var old_bearing := world.get_node_or_null("LockBearing") as CanvasItem
	_check(old_lock != null and old_lock.visible and old_lock.is_processing(), "default Classic LockHud is visible")
	_check(old_rwr != null and old_rwr.visible and old_rwr.is_processing(), "default Classic legacy RwrHud is visible")
	_check(old_bearing != null and old_bearing.visible and old_bearing.is_processing(), "default Classic LockBearing is visible")
	_check(world.get_node_or_null("TargetTracker") != null and world.get_node_or_null("TargetTracker").is_physics_processing(), "default Classic uses the legacy TargetTracker")
	classic.queue_free()
	await _frames(2)

	# Experimental mode flag: full new radar + AI + new RWR.
	_set_base_flags()
	GameConfig.new_mechanics_classic_mode = true
	var experimental: Control = await _new_scene()
	var exp_world := experimental.get_node(WORLD)
	var exp_enemy := exp_world.get_node("EnemyFighter") as Node2D
	var exp_ai: Node = exp_enemy.get("ai_controller")
	_check(exp_world.get_node_or_null("RadarSystem") != null, "NEW CLASSIC mounts the player new RadarSystem")
	_check(exp_world.get_node_or_null("RadarRwrHud") != null, "NEW CLASSIC mounts the new multi-source RWR")
	_check(exp_world.get_node_or_null("AIRadarSystem_EnemyFighter") != null, "NEW CLASSIC enemy AI creates its own new radar")
	_check(bool(exp_ai.get("_use_new_ai")) and exp_ai.get("_new_radar") != null, "NEW CLASSIC EnemyAI runs the experimental new-AI path")
	var exp_lock := experimental.get_node_or_null("LockHud") as CanvasItem
	_check(exp_lock != null and not exp_lock.visible, "NEW CLASSIC hides legacy LockHud")
	experimental.queue_free()
	await _frames(2)
	GameConfig.new_mechanics_classic_mode = false

	# Debug page exposes the new mode button as focus slot 8.
	GameSettings.debug_mode = true
	var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames(3)
	menu.call("_enter_debug_page")
	_check(int(menu.call("_debug_slot_at", Vector2(500.0, 600.0))) == 8, "Debug page has the NEW CLASSIC button at its own focus slot")
	menu.set("_debug_selected_mode", "ai_vs_ai")
	menu.set("_debug_focus", 8)
	menu.call("_debug_activate")
	_check(str(menu.get("_debug_selected_mode")) == "new_classic_1v1" and str(menu.get("_debug_selected_mode")) != "radar_test", "Debug NEW CLASSIC selection is distinct from AI VS AI / RADAR TEST")
	menu.queue_free()
	await _frames(2)
	GameSettings.debug_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.ai_vs_ai_mode = false
	GameSettings.touch_mode = false
	print("CLASSIC_ROLLBACK RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
