extends Control

## PC-only local two-player Classic PvP. Two battle views share one local
## authority: the left view runs both fighters; the right view is a snapshot
## mirror for P2. The shared overlay owns pause and the 5 s delayed result.

const BATTLE_SCENE := preload("res://scenes/main.tscn")
const BRIDGE_SCRIPT := preload("res://scripts/pvp_battle_bridge.gd")
const OVERLAY_SCRIPT := preload("res://scripts/pvp_overlay.gd")
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const PLAYER_DEATH_DELAY_SECONDS := 5.0
const MINIMAP_SIZE := Vector2(400.0, 400.0)
const HUD_MARGIN := 28.0
const HUD_STATUS_TOP := 446.0
const WORLD_MARKER_NAMES := ["RadarRangeIndicator", "RwrHud", "CannonReticleHud", "LockBearing"]

@onready var _left_container: SubViewportContainer = $Left
@onready var _right_container: SubViewportContainer = $Right
@onready var _left_viewport: SubViewport = $Left/Viewport
@onready var _right_viewport: SubViewport = $Right/Viewport

var _left_side: Control
var _right_side: Control
var _overlay: Control
var _host_link: RefCounted
var _client_link: RefCounted
var _left_player: Node2D
var _left_enemy: Node2D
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
	_host_link = load("res://scripts/pvp_local_link.gd").new()
	_client_link = load("res://scripts/pvp_local_link.gd").new()
	_host_link.set("is_host_side", true)
	_client_link.set("is_host_side", false)
	_host_link.set("peer", _client_link)
	_client_link.set("peer", _host_link)
	_overlay = OVERLAY_SCRIPT.new()
	_overlay.name = "PvpOverlay"
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.connect("resume_requested", Callable(self, "_on_resume"))
	_overlay.connect("restart_requested", Callable(self, "_on_rematch"))
	_overlay.connect("rematch_requested", Callable(self, "_on_rematch"))
	_overlay.connect("change_aircraft_requested", Callable(self, "_on_change_aircraft"))
	_overlay.connect("main_menu_requested", Callable(self, "_on_main_menu"))
	_left_side = _create_side(0)
	_left_viewport.add_child(_left_side)
	_finish_side(0, _left_side, _host_link)
	_right_side = _create_side(1)
	_right_viewport.add_child(_right_side)
	_finish_side(1, _right_side, _client_link)
	_left_player = _left_side.get_node("BattleView/BattleViewport/World/PlayerFighter") as Node2D
	_left_enemy = _left_side.get_node("BattleView/BattleViewport/World/EnemyFighter") as Node2D
	var left_touch := _left_side.get_node_or_null("TouchControls")
	if left_touch != null:
		left_touch.set("external_pause_mode", true)
		left_touch.connect("pause_requested", Callable(self, "_on_left_pause_requested"))


func _create_side(side_index: int) -> Control:
	GameConfig.clear_runtime_aircraft_aliases()
	GameConfig.ai_vs_ai_mode = false
	if side_index == 0:
		GameConfig.selected_player_aircraft_id = PvpConfig.p1_aircraft_id
		GameConfig.selected_player_aircraft_official = PvpConfig.p1_aircraft_official
		GameConfig.selected_ai_aircraft_id = PvpConfig.p2_aircraft_id
		GameConfig.selected_ai_aircraft_official = PvpConfig.p2_aircraft_official
	else:
		GameConfig.selected_player_aircraft_id = PvpConfig.p2_aircraft_id
		GameConfig.selected_player_aircraft_official = PvpConfig.p2_aircraft_official
		GameConfig.selected_ai_aircraft_id = PvpConfig.p1_aircraft_id
		GameConfig.selected_ai_aircraft_official = PvpConfig.p1_aircraft_official
	var scene: Control = BATTLE_SCENE.instantiate()
	scene.set("settlement_enabled", false)
	var enemy := scene.get_node_or_null("BattleView/BattleViewport/World/EnemyFighter")
	if enemy != null:
		enemy.set("ai_enabled", false)
	var touch := scene.get_node_or_null("TouchControls")
	if touch != null:
		touch.set("pvp_compact_layout", true)
		if side_index == 0:
			touch.set("external_pause_mode", true)
		else:
			touch.set("network_input_mode", true)
			touch.set("local_touch_state", true)
			touch.set("show_pause_button", false)
	return scene


func _finish_side(side_index: int, scene: Control, channel: RefCounted) -> void:
	var side_player := scene.get_node_or_null("BattleView/BattleViewport/World/PlayerFighter") as Node2D
	if side_player != null and side_player.has_signal("destroyed"):
		side_player.connect("destroyed", Callable(self, "_on_side_player_destroyed").bind(side_index))
	var bridge: Node = BRIDGE_SCRIPT.new()
	bridge.name = "PvpBattleBridge"
	bridge.set("is_authority", side_index == 0)
	bridge.set("_link", channel)
	scene.add_child(bridge)
	# Remove per-side single-player menus: the PvP root owns the shared overlay.
	for menu_name in ["PauseMenu", "DeathMenu"]:
		var menu := scene.get_node_or_null(menu_name)
		if menu != null:
			menu.queue_free()
	var flight := scene.get_node_or_null("FlightReadout") as Control
	var minimap := scene.get_node_or_null("Minimap") as Control
	if flight != null:
		flight.set("pixel_scale", 5.0)
		flight.position = Vector2(HUD_MARGIN, HUD_STATUS_TOP) if side_index == 0 else Vector2(1280.0 - HUD_MARGIN - 448.0, HUD_STATUS_TOP)
	if minimap != null:
		minimap.size = MINIMAP_SIZE
		minimap.position = Vector2(HUD_MARGIN, HUD_MARGIN) if side_index == 0 else Vector2(1280.0 - HUD_MARGIN - MINIMAP_SIZE.x, HUD_MARGIN)
	if side_index == 1:
		# Mirror only: no duplicate audio from the right view.
		for audio_name in ["BattleAudio", "FlightWindAudio", "UiAudio"]:
			var audio := scene.get_node_or_null(audio_name)
			if audio != null:
				audio.queue_free()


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
	var world := scene.get_node_or_null("BattleView/BattleViewport/World")
	if world == null:
		return
	for node_name in WORLD_MARKER_NAMES:
		var marker := world.get_node_or_null(NodePath(node_name)) as CanvasItem
		if marker != null:
			marker.visible = false


func _exit_tree() -> void:
	get_tree().paused = false
	PvpConfig.restore_input_map(_input_map_backup)
	_input_map_backup.clear()
	TouchInputState.reset()
