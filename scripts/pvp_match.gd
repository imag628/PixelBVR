extends Control

## PC-only local two-player Classic PvP.
##
## One shared battle world lives in the left view (P1 = PlayerFighter,
## P2 = EnemyFighter + the two player-style weapon states). The right view is
## a second camera/HUD shell sharing the same World2D: it has no second
## simulation, no snapshot mirror and no pvp_local_link/bridge. P2's input is
## applied directly to the shared P2 nodes by PvpP2Input.

const BATTLE_SCENE := preload("res://scenes/main.tscn")
const OVERLAY_SCRIPT := preload("res://scripts/pvp_overlay.gd")
const P2_INPUT_SCRIPT := preload("res://scripts/pvp_p2_input.gd")
const P2_TRACKER_SCRIPT := preload("res://scripts/target_tracker.gd")
const P2_WEAPON_SCRIPT := preload("res://scripts/weapon_selection.gd")
const DEBUG_VIEW_SCRIPT := preload("res://scripts/debug_view_controller.gd")
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const PLAYER_DEATH_DELAY_SECONDS := 5.0
const MINIMAP_SIZE := Vector2(400.0, 400.0)
const HUD_MARGIN := 28.0
const HUD_STATUS_TOP := 446.0
const WORLD_PATH := "BattleView/BattleViewport/World"
const WORLD_MARKER_NAMES := ["RadarRangeIndicator", "RwrHud", "CannonReticleHud", "LockBearing"]
const P2_KEEP_WORLD_NODES := ["RadarRangeIndicator", "RwrHud", "CannonReticleHud", "LockBearing", "Camera2D"]
const P2_REMOVE_ROOT_NODES := ["BattleFeedback", "BattleAudio", "FlightWindAudio", "UiAudio", "HitchMonitor", "AIDebugHud", "PauseMenu", "DeathMenu"]

@onready var _left_container: SubViewportContainer = $Left
@onready var _right_container: SubViewportContainer = $Right
@onready var _left_viewport: SubViewport = $Left/Viewport
@onready var _right_viewport: SubViewport = $Right/Viewport

var _left_side: Control
var _right_side: Control
var _overlay: Control
var _left_world: Node2D
var _left_battle_view: SubViewport
var _left_player: Node2D
var _left_enemy: Node2D
var _p2_tracker: Node
var _p2_weapon_state: Node
var _p2_input: Node
var _right_touch: Control
var _right_ui_shake: Node
var _right_destroyed_notice: Node
var _debug_view: Node
var _input_map_backup: Dictionary = {}
var _death_started: bool = false
var _result_shown: bool = false
var _death_timer: float = -1.0
var _winner_index: int = -1
var _scene_change_pending: bool = false


func _ready() -> void:
	GameSettings.load_settings_if_needed()
	PvpConfig.ensure_selections()
	PvpConfig.load_bindings()
	_input_map_backup = PvpConfig.apply_p1_to_input_map()
	GameConfig.ai_vs_ai_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameConfig.five_v_five_mode = false
	_create_overlay()
	_build_shared_world()
	_build_p2_view_shell()
	_setup_debug_view()


func _create_overlay() -> void:
	_overlay = OVERLAY_SCRIPT.new()
	_overlay.name = "PvpOverlay"
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.connect("resume_requested", Callable(self, "_on_resume"))
	_overlay.connect("restart_requested", Callable(self, "_on_rematch"))
	_overlay.connect("rematch_requested", Callable(self, "_on_rematch"))
	_overlay.connect("change_aircraft_requested", Callable(self, "_on_change_aircraft"))
	_overlay.connect("main_menu_requested", Callable(self, "_on_main_menu"))


func _build_shared_world() -> void:
	GameConfig.clear_runtime_aircraft_aliases()
	GameConfig.ai_vs_ai_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameConfig.five_v_five_mode = false
	GameConfig.selected_player_aircraft_id = PvpConfig.p1_aircraft_id
	GameConfig.selected_player_aircraft_official = PvpConfig.p1_aircraft_official
	GameConfig.selected_ai_aircraft_id = PvpConfig.p2_aircraft_id
	GameConfig.selected_ai_aircraft_official = PvpConfig.p2_aircraft_official

	var scene: Control = BATTLE_SCENE.instantiate()
	scene.set("settlement_enabled", false)
	var enemy := scene.get_node_or_null(WORLD_PATH + "/EnemyFighter")
	if enemy != null:
		enemy.set("ai_enabled", false)
	scene.set_meta("pvp_shared_world", true)
	var touch := scene.get_node_or_null("TouchControls") as Control
	if touch != null:
		touch.set("pvp_compact_layout", true)
		touch.set("external_pause_mode", true)
	_left_side = scene
	_left_viewport.add_child(scene)
	_left_battle_view = scene.get_node("BattleView/BattleViewport") as SubViewport
	_left_world = scene.get_node(WORLD_PATH) as Node2D
	_left_player = scene.get_node(WORLD_PATH + "/PlayerFighter") as Node2D
	_left_enemy = scene.get_node(WORLD_PATH + "/EnemyFighter") as Node2D

	# P2 HUD needs its own viewpoint tracker and weapon-selection state. They
	# live in the one shared world, beside P1's existing TargetTracker and
	# WeaponSelection.
	_p2_tracker = P2_TRACKER_SCRIPT.new()
	_p2_tracker.name = "P2TargetTracker"
	_p2_tracker.set("player_path", NodePath("../EnemyFighter"))
	_p2_tracker.set("enemy_path", NodePath("../PlayerFighter"))
	_left_world.add_child(_p2_tracker)
	_p2_weapon_state = P2_WEAPON_SCRIPT.new()
	_p2_weapon_state.name = "P2WeaponSelection"
	_p2_weapon_state.set("accept_input", false)
	_left_world.add_child(_p2_weapon_state)

	# Existing P1 world-space HUD nodes are shown only by the left camera.
	_set_hud_layer(_left_world, 2)
	# Camera2D has no per-camera 2D cull mask; a Viewport's canvas_cull_mask is
	# the supported way to hide the other player's world-space HUD from this
	# battle view. Both views still render the common world on layer 1.
	_left_battle_view.canvas_cull_mask = 1 | 2

	if touch != null:
		touch.connect("pause_requested", Callable(self, "_on_left_pause_requested"))
	if _left_player.has_signal("destroyed"):
		_left_player.connect("destroyed", Callable(self, "_on_side_player_destroyed").bind(0))
	if _left_enemy.has_signal("destroyed"):
		_left_enemy.connect("destroyed", Callable(self, "_on_side_player_destroyed").bind(1))
	_apply_pvp_layout(scene, 0)


func _build_p2_view_shell() -> void:
	# A main.tscn instance gives us the exact shipped P2 HUD layout. Strip its
	# simulation and retarget every world reference to the shared left world;
	# only its camera, HUD, input overlay and world-space HUD drawing remain.
	var scene: Control = BATTLE_SCENE.instantiate()
	scene.set_script(null)
	var right_world := scene.get_node(WORLD_PATH) as Node2D
	_retarget_p2_paths(scene, right_world)

	for node_name in P2_REMOVE_ROOT_NODES:
		var unwanted := scene.get_node_or_null(node_name)
		if unwanted != null:
			scene.remove_child(unwanted)
			unwanted.free()
	for child in right_world.get_children():
		if not P2_KEEP_WORLD_NODES.has(str(child.name)):
			right_world.remove_child(child)
			child.free()
	_set_hud_layer(right_world, 4)

	var flight := scene.get_node_or_null("FlightReadout") as Control
	if flight != null:
		flight.set("chaff_owner", "ai")
	var touch := scene.get_node_or_null("TouchControls") as Control
	if touch != null:
		touch.set("player_override", _left_enemy)
		touch.set("network_input_mode", true)
		touch.set("local_touch_state", true)
		touch.set("show_pause_button", false)
		touch.set("pvp_compact_layout", true)

	var right_view := scene.get_node("BattleView/BattleViewport") as SubViewport
	right_view.world_2d = _left_battle_view.world_2d
	right_view.canvas_cull_mask = 1 | 4
	_right_side = scene
	_right_viewport.add_child(scene)
	_apply_pvp_layout(scene, 1)
	_right_touch = touch
	_right_ui_shake = scene.get_node_or_null("UiShake")
	_right_destroyed_notice = scene.get_node_or_null("DestroyedTargetNotice")
	if _right_ui_shake != null and _left_enemy.has_signal("cannon_hit_taken"):
		_left_enemy.connect("cannon_hit_taken", Callable(self, "_on_p2_cannon_hit_taken"))

	_p2_input = P2_INPUT_SCRIPT.new()
	_p2_input.name = "PvpP2Input"
	_p2_input.call(
		"setup",
		_left_enemy,
		_left_world.get_node_or_null("EnemyMissileManager"),
		_left_world.get_node_or_null("EnemyCannonManager"),
		_left_world.get_node_or_null("ChaffField"),
		_p2_weapon_state,
		_right_touch
	)
	add_child(_p2_input)
	if _right_touch != null:
		_right_touch.connect("network_action", Callable(_p2_input, "_on_touch_action"))


func _set_hud_layer(world: Node, layer_mask: int) -> void:
	for node_name in WORLD_MARKER_NAMES:
		var marker := world.get_node_or_null(node_name) as CanvasItem
		if marker != null:
			marker.set("visibility_layer", layer_mask)


func _retarget_p2_paths(scene: Control, right_world: Node2D) -> void:
	var mapping := {
		"PlayerFighter": _left_enemy,
		"EnemyFighter": _left_player,
		"MissileManager": _left_world.get_node("EnemyMissileManager"),
		"EnemyMissileManager": _left_world.get_node("MissileManager"),
		"CannonManager": _left_world.get_node("EnemyCannonManager"),
		"EnemyCannonManager": _left_world.get_node("CannonManager"),
		"TargetTracker": _p2_tracker,
		"WeaponSelection": _p2_weapon_state,
		"ChaffField": _left_world.get_node("ChaffField"),
	}
	var stack: Array[Node] = [scene]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		for property in node.get_property_list():
			if int(property.get("type", -1)) != TYPE_NODE_PATH:
				continue
			if (int(property.get("usage", 0)) & PROPERTY_USAGE_STORAGE) == 0:
				continue
			var value = node.get(property["name"])
			if typeof(value) != TYPE_NODE_PATH:
				continue
			var target := node.get_node_or_null(value)
			if target == null:
				continue
			if target != right_world and not right_world.is_ancestor_of(target):
				continue
			var relative := String(right_world.get_path_to(target))
			var parts := relative.split("/", true)
			if parts.is_empty() or not mapping.has(parts[0]):
				continue
			var mapped: Node = mapping[parts[0]]
			if mapped == null:
				continue
			if parts.size() > 1:
				var suffix := "/".join(parts.slice(1))
				mapped = mapped.get_node_or_null(suffix)
			if mapped != null and mapped.is_inside_tree():
				node.set(property["name"], NodePath(String(mapped.get_path())))


func _apply_pvp_layout(scene: Control, side_index: int) -> void:
	var flight := scene.get_node_or_null("FlightReadout") as Control
	var minimap := scene.get_node_or_null("Minimap") as Control
	if flight != null:
		flight.set("pixel_scale", 5.0)
		flight.position = Vector2(HUD_MARGIN, HUD_STATUS_TOP) if side_index == 0 else Vector2(1280.0 - HUD_MARGIN - 448.0, HUD_STATUS_TOP)
	if minimap != null:
		minimap.size = MINIMAP_SIZE
		minimap.position = Vector2(HUD_MARGIN, HUD_MARGIN) if side_index == 0 else Vector2(1280.0 - HUD_MARGIN - MINIMAP_SIZE.x, HUD_MARGIN)


func _setup_debug_view() -> void:
	if not GameSettings.debug_mode:
		return
	var left_camera := _left_world.get_node_or_null("Camera2D") as Camera2D
	var right_camera := _right_side.get_node_or_null(WORLD_PATH + "/Camera2D") as Camera2D
	if left_camera == null or right_camera == null:
		return
	_debug_view = DEBUG_VIEW_SCRIPT.new()
	_debug_view.name = "DebugViewController"
	add_child(_debug_view)
	# 0 = normal split (P1 left, P2 right); 1 = both cameras watch P1;
	# 2 = both watch P2; 3 = both show the whole map; then wrap to normal.
	_debug_view.call(
		"setup",
		[left_camera, right_camera],
		[_left_player, _left_enemy],
		[[0, 1], [0, 0], [1, 1], [-1, -1]],
		["P1", "P2"]
	)


func _on_left_pause_requested() -> void:
	if not _overlay.is_open() and not _result_shown:
		_open_pause()


func _input(event: InputEvent) -> void:
	if get_viewport().is_input_handled():
		return
	if event is InputEventKey and event.pressed and not event.echo and int(event.keycode) == KEY_ESCAPE:
		if _overlay.is_open():
			return
		_open_pause()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _result_shown or _left_player == null or _left_enemy == null:
		return
	if not _death_started:
		if not bool(_left_player.get("alive")):
			_begin_death(1)
		elif not bool(_left_enemy.get("alive")):
			_begin_death(0)
		return
	_death_timer -= delta
	if _death_timer <= 0.0:
		_show_result()


func _begin_death(winner_index: int) -> void:
	if _death_started:
		return
	_death_started = true
	_winner_index = winner_index
	_death_timer = PLAYER_DEATH_DELAY_SECONDS


func _show_result() -> void:
	if _result_shown:
		return
	_result_shown = true
	get_tree().paused = true
	_overlay.call("open_result", _winner_index)


func _open_pause() -> void:
	if _overlay.is_open() or _result_shown:
		return
	get_tree().paused = true
	_overlay.call("open_pause")


func _on_resume() -> void:
	get_tree().paused = false


func _on_rematch() -> void:
	if _scene_change_pending:
		return
	_scene_change_pending = true
	get_tree().paused = false
	call_deferred("_reload_pvp_scene")


func _reload_pvp_scene() -> void:
	get_tree().reload_current_scene()


func _on_change_aircraft() -> void:
	if _scene_change_pending:
		return
	_scene_change_pending = true
	get_tree().paused = false
	PvpConfig.return_to_setup = true
	call_deferred("_return_to_main_menu")


func _on_main_menu() -> void:
	if _scene_change_pending:
		return
	_scene_change_pending = true
	get_tree().paused = false
	call_deferred("_return_to_main_menu")


func _return_to_main_menu() -> void:
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _on_side_player_destroyed(_world_position: Vector2, side_index: int) -> void:
	var scene := _left_side if side_index == 0 else _right_side
	if scene == null or not is_instance_valid(scene):
		return
	var world := scene.get_node_or_null(WORLD_PATH)
	if world == null:
		return
	for node_name in WORLD_MARKER_NAMES:
		var marker := world.get_node_or_null(node_name) as CanvasItem
		if marker != null:
			marker.visible = false
	# P2's view shell no longer owns a BattleFeedback node. Mirror its HUD
	# feedback from the shared destruction events so the right half also shakes
	# and shows TARGET DESTROYED when P2 destroys P1.
	if side_index == 0:
		if _right_ui_shake != null and is_instance_valid(_right_ui_shake):
			_right_ui_shake.call("trigger_destruction")
		if _right_destroyed_notice != null and is_instance_valid(_right_destroyed_notice):
			_right_destroyed_notice.call("show_notice")
	elif side_index == 1 and _right_ui_shake != null and is_instance_valid(_right_ui_shake):
		_right_ui_shake.call("trigger_destruction")


func _on_p2_cannon_hit_taken(_hit_position: Vector2) -> void:
	if _right_ui_shake != null and is_instance_valid(_right_ui_shake):
		_right_ui_shake.call("trigger_hit")


func _exit_tree() -> void:
	get_tree().paused = false
	PvpConfig.restore_input_map(_input_map_backup)
	_input_map_backup.clear()
	TouchInputState.reset()
