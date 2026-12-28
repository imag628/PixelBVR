extends SceneTree

## Headless regression for the debug camera and shared-world local PvP.
## Run: godot --headless --path <project> --script tools/pvp_shared_world_test.gd

const PVP_SCENE := "res://scenes/pvp_main.tscn"
const MAIN_SCENE := "res://scenes/main.tscn"
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("PVP_SHARED ", "PASS" if condition else "FAIL ", message)


func _frames(count: int = 3) -> void:
	for _i in range(count):
		await physics_frame


func _resolve(node: Node, property: String) -> Node:
	var value = node.get(property)
	if value == null:
		return null
	return node.get_node_or_null(value)


func _run() -> void:
	GameSettings.load_settings_if_needed()
	GameSettings.debug_mode = false

	# --- Single-world Debug view cycle ---------------------------------------
	GameSettings.debug_mode = true
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	root.add_child(main)
	await _frames()
	var single_world := main.get_node("BattleView/BattleViewport/World")
	var single_player := single_world.get_node("PlayerFighter")
	var single_enemy := single_world.get_node("EnemyFighter")
	var single_camera := single_world.get_node("Camera2D") as Camera2D
	var single_controller := main.get_node_or_null("DebugViewController")
	_check(single_controller != null, "single debug controller exists only in debug mode")
	if single_controller != null:
		_check(single_camera.get("_target") == single_player, "single debug starts on own aircraft")
		single_controller.call("cycle_view")
		_check(single_camera.get("_target") == single_enemy, "single debug cycle reaches enemy aircraft")
		var base_zoom: Vector2 = single_camera.get("_base_zoom")
		_check(bool(single_camera.call("is_debug_overview")) == false, "aircraft view is not overview")
		single_controller.call("cycle_view")
		_check(bool(single_camera.call("is_debug_overview")), "single debug cycle reaches whole-map overview")
		var vp_size := Vector2(single_camera.get_viewport().get_visible_rect().size)
		var expected_zoom := minf(vp_size.x / GameUnits.MAP_SIZE.x, vp_size.y / GameUnits.MAP_SIZE.y) * (1.0 - 0.04 * 2.0)
		_check(absf(single_camera.zoom.x - expected_zoom) < 0.00001, "overview zoom fits whole map with margin")
		_check(single_camera.global_position.distance_to(GameUnits.MAP_CENTER) < 0.01, "overview camera centred on map")
		single_controller.call("cycle_view")
		_check(single_camera.get("_target") == single_player and single_camera.zoom == base_zoom, "single debug cycle wraps to own aircraft and zoom")
		var v_down := InputEventKey.new()
		v_down.keycode = KEY_V
		v_down.physical_keycode = KEY_V
		v_down.pressed = true
		root.push_input(v_down)
		await process_frame
		_check(int(single_controller.call("get_view_index")) == 1 and single_camera.get("_target") == single_enemy, "V key event advances single debug view")
		var v_up := InputEventKey.new()
		v_up.keycode = KEY_V
		v_up.physical_keycode = KEY_V
		v_up.pressed = false
		root.push_input(v_up)
		await process_frame
	main.queue_free()
	await _frames()

	GameSettings.debug_mode = false
	var plain_main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	root.add_child(plain_main)
	await _frames()
	_check(plain_main.get_node_or_null("DebugViewController") == null, "debug controller absent when debug mode off")
	plain_main.queue_free()
	await _frames()

	# --- Shared-world local PvP ----------------------------------------------
	GameSettings.debug_mode = true
	PvpConfig.ensure_selections()
	var pvp: Control = (load(PVP_SCENE) as PackedScene).instantiate()
	root.add_child(pvp)
	await _frames(5)

	var left: Control = pvp.get("_left_side")
	var right: Control = pvp.get("_right_side")
	var left_world: Node2D = pvp.get("_left_world")
	var p1: Node2D = pvp.get("_left_player")
	var p2: Node2D = pvp.get("_left_enemy")
	var left_view: SubViewport = left.get_node("BattleView/BattleViewport")
	var right_view: SubViewport = right.get_node("BattleView/BattleViewport")
	_check(pvp.get_node_or_null("PvpBattleBridge") == null, "local PvP no longer runs a snapshot bridge")
	_check(pvp.get_node_or_null("PvpP2Input") != null, "P2 direct input driver exists")
	_check(p1 != null and p2 != null and p1 != p2, "P1 and P2 exist as distinct shared fighters")
	_check(left_world.get_node_or_null("P2TargetTracker") != null, "P2 has its own tracker in the shared world")
	_check(left_world.get_node_or_null("P2WeaponSelection") != null, "P2 has its own weapon selection in the shared world")
	_check(right_view.world_2d == left_view.world_2d, "right battle viewport shares left battle World2D")
	_check(pvp.get_node("Left/Viewport").world_2d != left_view.world_2d, "HUD output viewport remains separate from the battle world")
	var right_world: Node2D = right.get_node("BattleView/BattleViewport/World")
	_check(right_world.get_node_or_null("PlayerFighter") == null and right_world.get_node_or_null("EnemyFighter") == null, "right shell has no second aircraft simulation")
	_check(pvp.find_children("PlayerFighter", "", true, false).size() == 1, "only one PlayerFighter node exists in PvP scene")
	_check(pvp.find_children("EnemyFighter", "", true, false).size() == 1, "only one EnemyFighter node exists in PvP scene")

	var right_minimap := right.get_node("Minimap")
	var right_flight := right.get_node("FlightReadout")
	var right_camera := right_world.get_node("Camera2D") as Camera2D
	var left_camera := left_world.get_node("Camera2D") as Camera2D
	_check(_resolve(right_minimap, "player_path") == p2, "P2 minimap points at shared P2")
	_check(_resolve(right_minimap, "tracker_path") == left_world.get_node("P2TargetTracker"), "P2 minimap uses P2 tracker")
	_check(_resolve(right_minimap, "missile_manager_path") == left_world.get_node("EnemyMissileManager"), "P2 minimap friendly missiles are P2 managers")
	_check(_resolve(right_flight, "player_path") == p2, "P2 flight readout points at shared P2")
	_check(_resolve(right_flight, "weapon_state_path") == left_world.get_node("P2WeaponSelection"), "P2 readout uses P2 weapon selection")
	_check(_resolve(right_flight, "cannon_manager_path") == left_world.get_node("EnemyCannonManager"), "P2 readout uses P2 cannon manager")
	_check(str(right_flight.get("chaff_owner")) == "ai", "P2 readout reads P2 chaff owner")
	_check(_resolve(left.get_node("Minimap"), "player_path") == p1, "P1 minimap still points at shared P1")
	_check(right_camera.get("_target") == p2, "right camera follows P2")
	_check(left_camera.get("_target") == p1, "left camera follows P1")
	_check(right_view.canvas_cull_mask == 5 and left_view.canvas_cull_mask == 3, "battle viewports isolate own world-space HUD layers")
	_check(int(left_world.get_node("RwrHud").get("visibility_layer")) == 2, "P1 world HUD on layer 2")
	_check(int(right_world.get_node("RwrHud").get("visibility_layer")) == 4, "P2 world HUD on layer 4")
	_check(_resolve(right_world.get_node("RwrHud"), "player_path") == p2, "P2 RWR points at shared P2")
	_check(_resolve(right_world.get_node("RwrHud"), "missile_manager_path") == left_world.get_node("MissileManager"), "P2 RWR reads P1 missiles as incoming")
	_check(_resolve(right_world.get_node("RadarRangeIndicator"), "player_path") == p2, "P2 radar range indicator points at shared P2")
	_check(_resolve(right_world.get_node("CannonReticleHud"), "weapon_state_path") == left_world.get_node("P2WeaponSelection"), "P2 cannon reticle uses P2 weapon selection")
	_check(_resolve(right_world.get_node("CannonReticleHud"), "cannon_manager_path") == left_world.get_node("EnemyCannonManager"), "P2 cannon reticle uses P2 cannon manager")
	_check(_resolve(right_world.get_node("LockBearing"), "tracker_path") == left_world.get_node("P2TargetTracker"), "P2 lock bearing uses P2 tracker")
	_check(_resolve(right.get_node("LockHud"), "tracker_path") == left_world.get_node("P2TargetTracker"), "P2 lock readout uses P2 tracker")
	_check(right.get_node("TouchControls").get("player_override") == p2, "right touch controls steer P2 in shared world")
	var right_touch: Control = right.get_node("TouchControls")
	_check(right_touch.get("local_touch_state") == true and right_touch.get("network_input_mode") == true, "P2 touch uses local state and network action path")

	var p2_weapon: Node = left_world.get_node("P2WeaponSelection")
	_check(int(p2_weapon.get("selected_weapon")) == 0, "P2 starts with missile selected")
	right_touch.emit_signal("network_action", "switch_weapon")
	_check(int(p2_weapon.get("selected_weapon")) == 1, "P2 switch action reaches shared P2 weapon selection")
	right_touch.emit_signal("network_action", "switch_weapon")
	_check(int(p2_weapon.get("selected_weapon")) == 0, "P2 can switch back to missile")
	var chaff: Node = left_world.get_node("ChaffField")
	var p2_chaff_before := int(chaff.call("get_remaining_charges", "ai"))
	right_touch.emit_signal("network_action", "chaff_right")
	_check(int(chaff.call("get_remaining_charges", "ai")) == p2_chaff_before - 1, "P2 touch chaff action deploys from P2")
	_check(int(chaff.call("get_remaining_charges", "player")) == 20, "P2 chaff does not consume P1 charges")
	_check("19" in str(right_flight.call("get_chaff_text")), "P2 readout reflects P2 chaff count")

	var p2_input: Node = pvp.get_node("PvpP2Input")
	var p2_missiles: Node = left_world.get_node("EnemyMissileManager")
	right_touch.set("local_throttle_up", true)
	await _frames(2)
	_check(absf(float(p2_input.get("_throttle_target")) - 100.0) < 0.01, "P2 touch throttle-up feeds shared P2 input")
	right_touch.set("local_throttle_up", false)
	await _frames(1)
	var p2_missiles_before := int(p2.get("missile_count"))
	right_touch.set("local_fire_held", true)
	await _frames(2)
	_check(int(p2.get("missile_count")) == p2_missiles_before - 1, "P2 touch fire launches from shared P2")
	_check(p2_missiles.call("get_alive_missiles").size() >= 1, "P2 fired missile is in the one shared world")
	right_touch.set("local_fire_held", false)
	await _frames(1)

	# Debug cycle in shared-world PvP: normal split -> both P1 -> both P2 -> map -> normal.
	var dbg: Node = pvp.get_node_or_null("DebugViewController")
	_check(dbg != null and pvp.find_children("DebugViewController", "", true, false).size() == 1, "exactly one debug controller in local PvP")
	if dbg != null:
		_check(dbg.call("get_view_index") == 0 and left_camera.get("_target") == p1 and right_camera.get("_target") == p2, "PvP debug starts as normal split")
		dbg.call("cycle_view")
		_check(left_camera.get("_target") == p1 and right_camera.get("_target") == p1, "PvP debug view 1: both cameras on P1")
		dbg.call("cycle_view")
		_check(left_camera.get("_target") == p2 and right_camera.get("_target") == p2, "PvP debug view 2: both cameras on P2")
		dbg.call("cycle_view")
		_check(bool(left_camera.call("is_debug_overview")) and bool(right_camera.call("is_debug_overview")), "PvP debug view 3: both cameras on whole map")
		dbg.call("cycle_view")
		_check(left_camera.get("_target") == p1 and right_camera.get("_target") == p2 and dbg.call("get_view_index") == 0, "PvP debug wraps to normal split")
	_check(pvp.get_node_or_null("PvpBattleBridge") == null, "no bridge appeared after debug cycling")

	pvp.queue_free()
	await _frames()
	GameSettings.debug_mode = false
	if failures.is_empty():
		print("PVP_SHARED RESULT ALL PASS")
		quit(0)
	else:
		print("PVP_SHARED RESULT FAIL ", failures.size())
		for failure in failures:
			print("  - ", failure)
		quit(1)
