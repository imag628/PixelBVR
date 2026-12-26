extends Control

## PixelBVR main menu — first structural version.
## Top-left: title + small version. Left: vertical button list.
## Available now: solo, exit. lan, aircrafts, settings are visible but disabled.

const TITLE := "PIXELBVR"
const BATTLE_SCENE := "res://scenes/main.tscn"
const MENU_CLICK_STREAM := preload("res://assets/audio/ui_menu_click.ogg")
const MENU_CLICK_VOLUME_DB := -5.0

const TITLE_ORIGIN := Vector2(400.0, 130.0)
const TITLE_SCALE := 15.0
const VERSION_ORIGIN := Vector2(408.0, 235.0)
const VERSION_SCALE := 4.0
const BUTTON_LABEL_X := 485.0
const BUTTON_ARROW_X := 415.0
const BUTTON_START_Y := 500.0
const BUTTON_ROW_HEIGHT := 132.0
const BUTTON_SCALE := 8.0
## Match the in-game battle background dust dot size at camera zoom 3.3066667,
## with menu grid spacing at half the in-game spacing (density x2):
## dot size = 2 world px * zoom, grid spacing = 0.5 km * 100 * zoom, grey #808080.
const BATTLECAM_ZOOM := 3.306666667
const DUST_SPACING_PX := 50.0 * BATTLECAM_ZOOM
const DUST_DOT_SIZE_PX := 2.0 * BATTLECAM_ZOOM
const DUST_DRIFT_SPEED_MIN_PX_S := 8.0
const DUST_DRIFT_SPEED_MAX_PX_S := 22.0

const ITEMS := [
	{"id": "quickstart", "label": "QUICKSTART", "enabled": true},
	{"id": "solo", "label": "SOLO", "enabled": true},
	{"id": "lan", "label": "LAN", "enabled": false},
	{"id": "aircrafts", "label": "AIRCRAFTS", "enabled": false},
	{"id": "debug", "label": "DEBUG", "enabled": false},
	{"id": "settings", "label": "SETTINGS", "enabled": true},
	{"id": "exit", "label": "EXIT", "enabled": true},
]
const DIFFICULTIES := ["ARCADE", "REALISTIC", "FULLSIM", "EXPOWER"]
enum Page { MAIN, SOLO, SETTINGS, KEYS }

const SOLO_LEFT_X := 485.0
const SOLO_SUB_X := 535.0
const SOLO_ARROW_X := 465.0
const SOLO_RIGHT_X := 1280.0
const SOLO_SELECTOR_X := 1430.0
const SOLO_SELECTOR_LABEL_X := 1505.0
const SOLO_DIFF_ARROW_X := 1370.0
const SOLO_DIFF_LABEL_X := 1435.0
const SOLO_DIFF_START_Y := 900.0
const SOLO_DIFF_ROW_HEIGHT := 70.0

const SETTINGS_LABEL_X := 485.0
const SETTINGS_ARROW_X := 415.0
const SETTINGS_SLIDER_X0 := 485.0
const SETTINGS_SLIDER_X1 := 1485.0
const SETTINGS_SLIDER_Y := 610.0
const SETTINGS_DISPLAY_BUTTON := Rect2(485.0, 760.0, 520.0, 86.0)
const SETTINGS_TOUCH_TOGGLE := Rect2(1000.0, 884.0, 250.0, 68.0)
const SETTINGS_KEYS_BUTTON := Rect2(440.0, 1022.0, 900.0, 72.0)
const SETTINGS_BACK_RECT := Rect2(440.0, 1160.0, 300.0, 70.0)
const KEYS_HEADER_Y := 430.0
const KEYS_LIST_START_Y := 500.0
const KEYS_ROW_HEIGHT := 74.0
const KEYS_ARROW_X := 430.0
const KEYS_LABEL_X := 500.0
const KEYS_KEYBOX_X := 1420.0
const KEYS_KEYBOX_W := 480.0
const KEYS_BACK_RECT := Rect2(440.0, 1160.0, 300.0, 70.0)

const GLYPHS := {
	"A": ["01110", "10001", "11111", "10001", "10001"],
	"B": ["11110", "10001", "11110", "10001", "11110"],
	"C": ["01110", "10001", "10000", "10001", "01110"],
	"D": ["11110", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "11110", "10000", "11111"],
	"F": ["11111", "10000", "11110", "10000", "10000"],
	"G": ["01110", "10001", "10000", "10011", "01111"],
	"H": ["10001", "10001", "11111", "10001", "10001"],
	"I": ["01110", "00100", "00100", "00100", "01110"],
	"J": ["00111", "00010", "00010", "10010", "01100"],
	"K": ["10001", "10010", "11100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001"],
	"O": ["01110", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "11110", "10000", "10000"],
	"Q": ["01110", "10001", "10001", "10101", "01110"],
	"R": ["11110", "10001", "11110", "10010", "10001"],
	"S": ["01111", "10000", "01110", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "01110"],
	"V": ["10001", "10001", "10001", "01010", "00100"],
	"W": ["10001", "10001", "10101", "10101", "01010"],
	"X": ["10001", "01010", "00100", "01010", "10001"],
	"Y": ["10001", "01010", "00100", "00100", "00100"],
	"Z": ["11111", "00001", "00010", "00100", "11111"],
	"0": ["01110", "10001", "10001", "10001", "01110"],
	"1": ["00100", "01100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00010", "00100", "11111"],
	"3": ["11110", "00001", "01110", "00001", "11110"],
	"4": ["10010", "10010", "11111", "00010", "00010"],
	"5": ["11111", "10000", "11110", "00001", "11110"],
	"6": ["01110", "10000", "11110", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000"],
	"8": ["01110", "10001", "01110", "10001", "01110"],
	"9": ["01110", "10001", "01111", "00001", "01110"],
	".": ["00000", "00000", "00000", "00110", "00110"],
	"-": ["00000", "00000", "11111", "00000", "00000"],
	"_": ["00000", "00000", "00000", "00000", "11111"],
	"/": ["00001", "00010", "00100", "01000", "10000"],
	"%": ["11001", "11010", "00100", "01011", "10011"],
	">": ["01000", "01100", "01110", "01100", "01000"],
	"<": ["00010", "00110", "01110", "00110", "00010"],
}

const CELL_ADVANCE := 6.0
const GLYPH_H := 5
var _selected: int = 0
var _page: int = Page.MAIN
var _difficulty_index: int = 1
var _solo_hover: String = ""
var _settings_focus: int = 0
var _settings_dragging_volume: bool = false
var _keys_focus: int = 0
var _waiting_binding: int = -1
var _battle_start_pending: bool = false
var _exit_pending: bool = false
var _menu_click_player: AudioStreamPlayer
var _dust_offset: Vector2 = Vector2.ZERO
var _dust_velocity: Vector2 = Vector2.ZERO
var _dust_rng := RandomNumberGenerator.new()


func _ready() -> void:
	GameConfig.reload()
	GameSettings.load_settings()
	_menu_click_player = AudioStreamPlayer.new()
	_menu_click_player.name = "MenuClickAudio"
	_menu_click_player.stream = MENU_CLICK_STREAM
	_menu_click_player.volume_db = MENU_CLICK_VOLUME_DB
	add_child(_menu_click_player)
	set_process_unhandled_input(true)
	set_process(true)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_selected = 0
	_difficulty_index = clampi(GameSettings.last_classic_1v1_difficulty_index, 0, DIFFICULTIES.size() - 1)
	_dust_rng.randomize()
	_dust_offset = Vector2(
		_dust_rng.randf_range(0.0, DUST_SPACING_PX),
		_dust_rng.randf_range(0.0, DUST_SPACING_PX)
	)
	var angle := _dust_rng.randf_range(0.0, TAU)
	var speed := _dust_rng.randf_range(DUST_DRIFT_SPEED_MIN_PX_S, DUST_DRIFT_SPEED_MAX_PX_S)
	_dust_velocity = Vector2(cos(angle), sin(angle)) * speed


func _process(delta: float) -> void:
	# Uniform drift; wrap modulo grid spacing so the tiled star field is seamless.
	_dust_offset.x = fposmod(_dust_offset.x + _dust_velocity.x * delta, DUST_SPACING_PX)
	_dust_offset.y = fposmod(_dust_offset.y + _dust_velocity.y * delta, DUST_SPACING_PX)
	queue_redraw()


func _button_rect(index: int) -> Rect2:
	var display_index := _visible_item_indices().find(index)
	if display_index < 0:
		# Hidden entries (DEBUG outside debug mode) must not be clickable/hoverable.
		return Rect2(-10000.0, -10000.0, 0.0, 0.0)
	return Rect2(Vector2(110.0, BUTTON_START_Y + display_index * BUTTON_ROW_HEIGHT - 18.0), Vector2(1100.0, 88.0))


func _visible_item_indices() -> Array:
	var result: Array = []
	for i in range(ITEMS.size()):
		var item: Dictionary = ITEMS[i]
		if str(item["id"]) == "debug" and not GameSettings.debug_mode:
			continue
		result.append(i)
	return result


func _active_indices() -> Array:
	var result: Array = []
	for i in _visible_item_indices():
		if bool(ITEMS[i]["enabled"]):
			result.append(i)
	return result


func _move_selection(direction: int) -> void:
	var active := _active_indices()
	var pos := active.find(_selected)
	if pos < 0:
		pos = 0
	else:
		pos = posmod(pos + direction, active.size())
	_selected = int(active[pos])
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = int(event.keycode)
		var physical_key := int(event.physical_keycode)
		# Hidden debug-mode shortcut on the top-level main menu. Session only:
		# GameSettings.debug_mode is never written to settings.cfg and a fresh
		# game process starts with it disabled.
		if _page == Page.MAIN and event.ctrl_pressed and event.shift_pressed and (key == KEY_D or physical_key == KEY_D):
			GameSettings.debug_mode = not GameSettings.debug_mode
			_play_menu_click()
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if _page == Page.SETTINGS:
			if key == KEY_ESCAPE or key == KEY_BACKSPACE:
				_return_to_main()
			elif key == KEY_UP or key == KEY_W:
				_settings_focus = maxi(0, _settings_focus - 1)
				queue_redraw()
			elif key == KEY_DOWN or key == KEY_S:
				_settings_focus = mini(4, _settings_focus + 1)
				queue_redraw()
			elif key == KEY_LEFT or key == KEY_A:
				_settings_adjust(-1)
			elif key == KEY_RIGHT or key == KEY_D:
				_settings_adjust(1)
			elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				_settings_activate()
			get_viewport().set_input_as_handled()
			return
		if _page == Page.KEYS:
			if _waiting_binding >= 0:
				var raw_key := key
				if raw_key == KEY_ESCAPE or physical_key == KEY_ESCAPE:
					_waiting_binding = -1
					queue_redraw()
				elif raw_key == KEY_ENTER or physical_key == KEY_ENTER or raw_key == KEY_KP_ENTER or physical_key == KEY_KP_ENTER:
					# Enter is reserved for menu confirmation; never bind it.
					pass
				else:
					var chosen := physical_key if physical_key != 0 else raw_key
					if not GameSettings.is_reserved_key(chosen):
						var action := str(GameSettings.ACTIONS[_waiting_binding]["action"])
						GameSettings.set_binding(action, chosen)
						_waiting_binding = -1
						_play_menu_click()
						queue_redraw()
				get_viewport().set_input_as_handled()
				return
			if key == KEY_ESCAPE or key == KEY_BACKSPACE:
				_page = Page.SETTINGS
				_keys_focus = 0
				_waiting_binding = -1
				queue_redraw()
			elif key == KEY_UP or key == KEY_W:
				_keys_focus = posmod(_keys_focus - 1, GameSettings.ACTIONS.size() + 1)
				queue_redraw()
			elif key == KEY_DOWN or key == KEY_S:
				_keys_focus = posmod(_keys_focus + 1, GameSettings.ACTIONS.size() + 1)
				queue_redraw()
			elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				if _keys_focus < GameSettings.ACTIONS.size():
					_waiting_binding = _keys_focus
					_play_menu_click()
				else:
					_page = Page.SETTINGS
					_keys_focus = 0
					_play_menu_click()
				queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if _page == Page.SOLO:
			if key == KEY_ESCAPE or key == KEY_BACKSPACE:
				_return_to_main()
			elif key == KEY_UP or key == KEY_W:
				_cycle_difficulty(-1)
			elif key == KEY_DOWN or key == KEY_S:
				_cycle_difficulty(1)
			elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				_start_battle()
			get_viewport().set_input_as_handled()
			return
		if key == KEY_UP or key == KEY_W:
			_move_selection(-1)
			get_viewport().set_input_as_handled()
		elif key == KEY_DOWN or key == KEY_S:
			_move_selection(1)
			get_viewport().set_input_as_handled()
		elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			_activate(_selected)
			get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if _page == Page.SETTINGS:
		_gui_input_settings(event)
		return
	if _page == Page.KEYS:
		_gui_input_keys(event)
		return
	if _page == Page.SOLO:
		if event is InputEventMouseMotion:
			var hover := ""
			for i in range(DIFFICULTIES.size()):
				if _solo_diff_rect(i).has_point(event.position):
					hover = "diff_%d" % i
					break
			if hover == "" and _solo_start_rect().has_point(event.position):
				hover = "start"
			elif hover == "" and _solo_back_rect().has_point(event.position):
				hover = "back"
			if hover != _solo_hover:
				_solo_hover = hover
				queue_redraw()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if _solo_start_rect().has_point(event.position):
				get_viewport().set_input_as_handled()
				_start_battle()
				return
			if _solo_back_rect().has_point(event.position):
				_play_menu_click()
				_return_to_main()
				get_viewport().set_input_as_handled()
				return
			if Rect2(440.0, 600.0, 420.0, 72.0).has_point(event.position):
				# The active 1V1 mode entry: already selected, feedback only.
				_play_menu_click()
				get_viewport().set_input_as_handled()
				return
			for i in range(DIFFICULTIES.size()):
				if _solo_diff_rect(i).has_point(event.position):
					_set_difficulty_index(i)
					_solo_hover = "diff_%d" % i
					_play_menu_click()
					queue_redraw()
					get_viewport().set_input_as_handled()
					return
		return
	if event is InputEventMouseMotion:
		for i in range(ITEMS.size()):
			if _button_rect(i).has_point(event.position) and bool(ITEMS[i]["enabled"]):
				if _selected != i:
					_selected = i
					queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in range(ITEMS.size()):
			if _button_rect(i).has_point(event.position):
				if bool(ITEMS[i]["enabled"]):
					_selected = i
					queue_redraw()
					_activate(i)
				get_viewport().set_input_as_handled()
				return


func _activate(index: int) -> void:
	if index < 0 or index >= ITEMS.size() or not bool(ITEMS[index]["enabled"]):
		return
	var item_id := str(ITEMS[index]["id"])
	if item_id == "exit" and _exit_pending:
		return
	_play_menu_click()
	match item_id:
		"quickstart":
			_start_quickstart()
		"solo":
			_enter_solo()
		"settings":
			_enter_settings()
		"exit":
			_exit_pending = true
			_quit_after_click()


func _play_menu_click() -> void:
	if _menu_click_player != null:
		_menu_click_player.play()


func _quit_after_click() -> void:
	# Let the short menu click finish before quitting the process.
	await get_tree().create_timer(0.12).timeout
	get_tree().quit()


func _enter_solo() -> void:
	_page = Page.SOLO
	_solo_hover = ""
	queue_redraw()


func _return_to_main() -> void:
	_page = Page.MAIN
	_selected = 0
	_solo_hover = ""
	_settings_dragging_volume = false
	_waiting_binding = -1
	queue_redraw()


func _enter_settings() -> void:
	_page = Page.SETTINGS
	_settings_focus = 0
	_settings_dragging_volume = false
	queue_redraw()


func _settings_track_rect() -> Rect2:
	return Rect2(SETTINGS_SLIDER_X0, SETTINGS_SLIDER_Y - 28.0, SETTINGS_SLIDER_X1 - SETTINGS_SLIDER_X0, 56.0)


func _settings_slot_at(position: Vector2) -> int:
	if _settings_track_rect().has_point(position):
		return 0
	if SETTINGS_DISPLAY_BUTTON.has_point(position):
		return 1
	if SETTINGS_TOUCH_TOGGLE.has_point(position):
		return 2
	if SETTINGS_KEYS_BUTTON.has_point(position):
		return 3
	if SETTINGS_BACK_RECT.has_point(position):
		return 4
	return -1


func _settings_adjust(direction: int) -> void:
	if _settings_focus == 0:
		GameSettings.set_master_volume(GameSettings.master_volume + float(direction) * 0.05)
		GameSettings.save_settings()
		_play_menu_click()
		queue_redraw()
	elif _settings_focus == 1:
		_toggle_fullscreen()
	elif _settings_focus == 2:
		_toggle_touch_mode()


func _settings_activate() -> void:
	match _settings_focus:
		1:
			_toggle_fullscreen()
		2:
			_toggle_touch_mode()
		3:
			_enter_keybindings()
		4:
			_play_menu_click()
			_return_to_main()


func _toggle_fullscreen() -> void:
	_play_menu_click()
	GameSettings.set_fullscreen(not GameSettings.fullscreen)
	GameSettings.save_settings()
	queue_redraw()


func _toggle_touch_mode() -> void:
	_play_menu_click()
	GameSettings.set_touch_mode(not GameSettings.touch_mode)
	GameSettings.save_settings()
	queue_redraw()


func _set_volume_from_x(x: float) -> void:
	var value := clampf((x - SETTINGS_SLIDER_X0) / (SETTINGS_SLIDER_X1 - SETTINGS_SLIDER_X0), 0.0, 1.0)
	GameSettings.set_master_volume(value)
	queue_redraw()


func _gui_input_settings(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _settings_dragging_volume:
			_set_volume_from_x(event.position.x)
			return
		var hit := _settings_slot_at(event.position)
		if hit >= 0 and _settings_focus != hit:
			_settings_focus = hit
			queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _settings_track_rect().has_point(event.position):
				_settings_focus = 0
				_settings_dragging_volume = true
				_set_volume_from_x(event.position.x)
				_play_menu_click()
				get_viewport().set_input_as_handled()
				return
			var hit := _settings_slot_at(event.position)
			if hit >= 0:
				_settings_focus = hit
				_settings_activate()
				get_viewport().set_input_as_handled()
		elif _settings_dragging_volume:
			_settings_dragging_volume = false
			GameSettings.save_settings()
			queue_redraw()
			get_viewport().set_input_as_handled()


func _enter_keybindings() -> void:
	_play_menu_click()
	_page = Page.KEYS
	_keys_focus = 0
	_waiting_binding = -1
	queue_redraw()


func _keys_row_rect(index: int) -> Rect2:
	return Rect2(Vector2(390.0, KEYS_LIST_START_Y + index * KEYS_ROW_HEIGHT - 16.0), Vector2(1600.0, 64.0))


func _gui_input_keys(event: InputEvent) -> void:
	if _waiting_binding >= 0:
		if event is InputEventMouseButton and event.pressed:
			_waiting_binding = -1
			queue_redraw()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		var hit := -1
		for i in range(GameSettings.ACTIONS.size()):
			if _keys_row_rect(i).has_point(event.position):
				hit = i
				break
		if hit < 0 and KEYS_BACK_RECT.has_point(event.position):
			hit = GameSettings.ACTIONS.size()
		if hit >= 0 and _keys_focus != hit:
			_keys_focus = hit
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in range(GameSettings.ACTIONS.size()):
			if _keys_row_rect(i).has_point(event.position):
				_keys_focus = i
				_waiting_binding = i
				_play_menu_click()
				queue_redraw()
				get_viewport().set_input_as_handled()
				return
		if KEYS_BACK_RECT.has_point(event.position):
			_play_menu_click()
			_page = Page.SETTINGS
			_keys_focus = 0
			queue_redraw()
			get_viewport().set_input_as_handled()


func _cycle_difficulty(direction: int) -> void:
	_set_difficulty_index(posmod(_difficulty_index + direction, DIFFICULTIES.size()))
	_play_menu_click()
	queue_redraw()


func _set_difficulty_index(index: int) -> void:
	_difficulty_index = clampi(index, 0, DIFFICULTIES.size() - 1)
	# Persist every choice so Quickstart follows the last Classic 1v1 choice,
	# even if the player changes difficulty and then backs out.
	GameSettings.set_last_classic_1v1_difficulty(_difficulty_index)
	GameSettings.save_settings()


func _start_battle() -> void:
	if _battle_start_pending:
		return
	_play_menu_click()
	# Solo page currently uses the default F-35A for both sides.
	GameConfig.selected_player_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	GameConfig.selected_ai_aircraft_id = GameConfig.DEFAULT_AIRCRAFT_ID
	_begin_battle(_difficulty_index)


func _start_quickstart() -> void:
	## Main menu Quickstart: straight into Classic 1v1. Each side independently
	## picks a random available aircraft (currently only f35a_current); AI
	## difficulty follows the last saved Classic 1v1 choice.
	if _battle_start_pending:
		return
	var ids := GameConfig.get_aircraft_ids()
	var player_id := GameConfig.DEFAULT_AIRCRAFT_ID
	var ai_id := GameConfig.DEFAULT_AIRCRAFT_ID
	if not ids.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		player_id = str(ids[rng.randi_range(0, ids.size() - 1)])
		ai_id = str(ids[rng.randi_range(0, ids.size() - 1)])
	GameConfig.selected_player_aircraft_id = player_id
	GameConfig.selected_ai_aircraft_id = ai_id
	_difficulty_index = clampi(GameSettings.last_classic_1v1_difficulty_index, 0, DIFFICULTIES.size() - 1)
	_begin_battle(_difficulty_index)


func _begin_battle(difficulty_index: int) -> void:
	if _battle_start_pending:
		return
	_battle_start_pending = true
	_difficulty_index = clampi(difficulty_index, 0, DIFFICULTIES.size() - 1)
	GameConfig.selected_ai_difficulty_index = _difficulty_index
	GameSettings.set_last_classic_1v1_difficulty(_difficulty_index)
	GameSettings.save_settings()
	# Defer the scene change until after the current input event has finished:
	# change_scene_to_file() frees this menu, so input handlers must not access
	# the menu/viewport again after changing scenes (exported builds crashed
	# with an access violation when START did that synchronously).
	call_deferred("_finish_battle_start")


func _finish_battle_start() -> void:
	# Keep the menu alive long enough for the short menu click to finish.
	await get_tree().create_timer(0.12).timeout
	get_tree().change_scene_to_file(BATTLE_SCENE)


func _solo_diff_rect(index: int) -> Rect2:
	return Rect2(Vector2(1340.0, SOLO_DIFF_START_Y + index * SOLO_DIFF_ROW_HEIGHT - 18.0), Vector2(700.0, 62.0))


func _solo_start_rect() -> Rect2:
	return Rect2(2020.0, 1210.0, 360.0, 96.0)


func _solo_back_rect() -> Rect2:
	return Rect2(440.0, 1110.0, 300.0, 70.0)


func _draw() -> void:
	# Clean black canvas; final art/background is intentionally not defined yet.
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK, true)
	_draw_dust_field()
	_draw_text(TITLE, TITLE_ORIGIN, TITLE_SCALE, Color(0.96, 0.96, 0.96, 1.0))
	var version_text := str(ProjectSettings.get_setting("application/config/version", "v0.1"))
	_draw_text(version_text, VERSION_ORIGIN, VERSION_SCALE, Color(0.62, 0.66, 0.72, 1.0))
	if GameSettings.debug_mode:
		_draw_text("DEBUG MODE ON", Vector2(VERSION_ORIGIN.x, VERSION_ORIGIN.y + 34.0), 3.0, Color(1.0, 0.72, 0.35, 1.0))
	if _page == Page.SOLO:
		_draw_solo_page()
	elif _page == Page.SETTINGS:
		_draw_settings_page()
	elif _page == Page.KEYS:
		_draw_keybindings_page()
	else:
		_draw_main_menu()
	if not GameConfig.get_errors().is_empty():
		_draw_text("CONFIG ERROR - SEE config/config_errors.txt", Vector2(400.0, 1320.0), 4.0, Color(1.0, 0.42, 0.42, 1.0))


func _draw_main_menu() -> void:
	var visible_indices := _visible_item_indices()
	for display_index in range(visible_indices.size()):
		var i := int(visible_indices[display_index])
		var item: Dictionary = ITEMS[i]
		var enabled := bool(item["enabled"])
		var selected := enabled and i == _selected
		var y := BUTTON_START_Y + display_index * BUTTON_ROW_HEIGHT
		var color := Color(0.42, 0.42, 0.42, 1.0)
		if enabled:
			color = Color(0.94, 0.94, 0.94, 1.0) if selected else Color(0.72, 0.75, 0.80, 1.0)
		if selected:
			_draw_text(">", Vector2(BUTTON_ARROW_X, y), BUTTON_SCALE, Color(0.96, 0.96, 0.96, 1.0))
		_draw_text(str(item["label"]), Vector2(BUTTON_LABEL_X, y), BUTTON_SCALE, color)


func _draw_solo_page() -> void:
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var dim := Color(0.42, 0.42, 0.42, 1.0)
	var heading_color := Color(0.64, 0.70, 0.78, 1.0)
	# Subtle divider between mode list and the selected-mode settings.
	draw_line(Vector2(1190.0, 430.0), Vector2(1190.0, 1280.0), Color(0.24, 0.27, 0.31, 1.0), 2.0, false)
	# ----- Left: solo mode hierarchy -----
	_draw_text("CLASSIC", Vector2(SOLO_LEFT_X, 500.0), 7.0, light)
	_draw_text(">", Vector2(SOLO_ARROW_X, 620.0), 8.0, white)
	_draw_text("1V1", Vector2(SOLO_SUB_X, 620.0), 8.0, white)
	_draw_text("NVN", Vector2(SOLO_SUB_X, 752.0), 8.0, dim)
	_draw_text("CREATIVE", Vector2(SOLO_LEFT_X, 910.0), 8.0, dim)
	_draw_text("BACK", Vector2(SOLO_LEFT_X, 1135.0), 7.0, white if _solo_hover == "back" else light)
	# ----- Right: player/AI aircraft and AI difficulty -----
	_draw_text("PLAYER AIRCRAFT", Vector2(SOLO_RIGHT_X, 462.0), 5.0, heading_color)
	_draw_text("<", Vector2(SOLO_SELECTOR_X, 535.0), 7.0, dim)
	_draw_text("F-35A", Vector2(SOLO_SELECTOR_LABEL_X, 535.0), 7.0, white)
	_draw_text(">", Vector2(SOLO_SELECTOR_LABEL_X + 30.0 * 7.0 + 42.0, 535.0), 7.0, dim)
	_draw_text("AI AIRCRAFT", Vector2(SOLO_RIGHT_X, 635.0), 5.0, heading_color)
	_draw_text("<", Vector2(SOLO_SELECTOR_X, 705.0), 7.0, dim)
	_draw_text("F-35A", Vector2(SOLO_SELECTOR_LABEL_X, 705.0), 7.0, white)
	_draw_text(">", Vector2(SOLO_SELECTOR_LABEL_X + 30.0 * 7.0 + 42.0, 705.0), 7.0, dim)
	_draw_text("AI DIFFICULTY", Vector2(SOLO_RIGHT_X, 812.0), 5.0, heading_color)
	for i in range(DIFFICULTIES.size()):
		var y := SOLO_DIFF_START_Y + i * SOLO_DIFF_ROW_HEIGHT
		var selected := i == _difficulty_index
		var hovered := _solo_hover == "diff_%d" % i
		var color := white if selected else light
		if hovered and not selected:
			color = white
		if selected:
			_draw_text(">", Vector2(SOLO_DIFF_ARROW_X, y), 6.0, white)
		_draw_text(DIFFICULTIES[i], Vector2(SOLO_DIFF_LABEL_X, y), 6.0, color)
	# START button in the lower-right.
	var start_rect := _solo_start_rect()
	var start_hovered := _solo_hover == "start"
	if start_hovered:
		draw_rect(start_rect, Color(0.10, 0.12, 0.15, 1.0), true)
	draw_rect(start_rect, white, false, 3.0)
	var start_width := (("START".length() * 6.0 - 1.0) * 8.0)
	_draw_text("START", start_rect.position + Vector2((start_rect.size.x - start_width) * 0.5, (start_rect.size.y - 40.0) * 0.5), 8.0, white)


func _draw_settings_page() -> void:
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var dim := Color(0.32, 0.34, 0.38, 1.0)
	# --- Master volume slider ---
	var focus_color := white
	if _settings_focus == 0:
		_draw_text(">", Vector2(SETTINGS_ARROW_X, 500.0), 7.0, focus_color)
	_draw_text("MASTER VOLUME", Vector2(SETTINGS_LABEL_X, 500.0), 7.0, white if _settings_focus == 0 else light)
	var track_rect := Rect2(SETTINGS_SLIDER_X0, SETTINGS_SLIDER_Y - 3.0, SETTINGS_SLIDER_X1 - SETTINGS_SLIDER_X0, 6.0)
	draw_rect(track_rect, Color(0.28, 0.31, 0.36, 1.0), true)
	var fill_w := (SETTINGS_SLIDER_X1 - SETTINGS_SLIDER_X0) * GameSettings.master_volume
	draw_rect(Rect2(SETTINGS_SLIDER_X0, track_rect.position.y, fill_w, 6.0), Color(0.72, 0.78, 0.86, 1.0), true)
	var knob_x := SETTINGS_SLIDER_X0 + fill_w
	draw_rect(Rect2(knob_x - 12.0, SETTINGS_SLIDER_Y - 24.0, 24.0, 48.0), white, true)
	_draw_text("%d%%" % int(round(GameSettings.master_volume * 100.0)), Vector2(SETTINGS_SLIDER_X1 + 48.0, SETTINGS_SLIDER_Y - 15.0), 6.0, white)
	# --- Display mode ---
	if _settings_focus == 1:
		_draw_text(">", Vector2(SETTINGS_ARROW_X, 690.0), 7.0, focus_color)
	_draw_text("DISPLAY MODE", Vector2(SETTINGS_LABEL_X, 690.0), 7.0, white if _settings_focus == 1 else light)
	draw_rect(SETTINGS_DISPLAY_BUTTON, Color.BLACK, true)
	if _settings_focus == 1:
		draw_rect(SETTINGS_DISPLAY_BUTTON, Color(0.10, 0.12, 0.15, 1.0), true)
	draw_rect(SETTINGS_DISPLAY_BUTTON, white if _settings_focus == 1 else Color(0.45, 0.48, 0.54, 1.0), false, 3.0)
	var display_text := "FULLSCREEN" if GameSettings.fullscreen else "WINDOWED"
	_draw_text(display_text, SETTINGS_DISPLAY_BUTTON.position + Vector2(30.0, (SETTINGS_DISPLAY_BUTTON.size.y - 35.0) * 0.5), 7.0, white)
	# --- Touch mode switch ---
	if _settings_focus == 2:
		_draw_text(">", Vector2(SETTINGS_ARROW_X, 900.0), 7.0, focus_color)
	_draw_text("TOUCH MODE", Vector2(SETTINGS_LABEL_X, 900.0), 7.0, white if _settings_focus == 2 else light)
	draw_rect(SETTINGS_TOUCH_TOGGLE, Color.BLACK, true)
	if _settings_focus == 2:
		draw_rect(SETTINGS_TOUCH_TOGGLE, Color(0.10, 0.12, 0.15, 1.0), true)
	draw_rect(SETTINGS_TOUCH_TOGGLE, white if _settings_focus == 2 else Color(0.45, 0.48, 0.54, 1.0), false, 3.0)
	var knob_size := Vector2(118.0, 54.0)
	var touch_knob_x: float = SETTINGS_TOUCH_TOGGLE.position.x + SETTINGS_TOUCH_TOGGLE.size.x - knob_size.x - 7.0 if GameSettings.touch_mode else SETTINGS_TOUCH_TOGGLE.position.x + 7.0
	var knob_rect := Rect2(touch_knob_x, SETTINGS_TOUCH_TOGGLE.position.y + 7.0, knob_size.x, knob_size.y)
	draw_rect(knob_rect, white if GameSettings.touch_mode else Color(0.24, 0.27, 0.31, 1.0), true)
	if not GameSettings.touch_mode:
		draw_rect(knob_rect, Color(0.72, 0.75, 0.80, 1.0), false, 2.0)
	var switch_text := "ON" if GameSettings.touch_mode else "OFF"
	var switch_text_width := (switch_text.length() * 6.0 - 1.0) * 6.0
	_draw_text(switch_text, knob_rect.position + Vector2((knob_rect.size.x - switch_text_width) * 0.5, (knob_rect.size.y - 30.0) * 0.5), 6.0, Color.BLACK if GameSettings.touch_mode else white)
	# --- Key bindings entry ---
	if _settings_focus == 3:
		_draw_text(">", Vector2(SETTINGS_ARROW_X, 1045.0), 7.0, focus_color)
	_draw_text("KEY BINDINGS", Vector2(SETTINGS_LABEL_X, 1045.0), 7.0, white if _settings_focus == 3 else light)
	# --- Back ---
	if _settings_focus == 4:
		_draw_text(">", Vector2(SETTINGS_ARROW_X, 1180.0), 7.0, focus_color)
	_draw_text("BACK", Vector2(SETTINGS_LABEL_X, 1180.0), 7.0, white if _settings_focus == 4 else light)


func _draw_keybindings_page() -> void:
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var dim := Color(0.50, 0.53, 0.58, 1.0)
	_draw_text("KEY BINDINGS", Vector2(485.0, KEYS_HEADER_Y), 8.0, white)
	var rect_arrow_color := white
	for i in range(GameSettings.ACTIONS.size()):
		var entry: Dictionary = GameSettings.ACTIONS[i]
		var y := KEYS_LIST_START_Y + i * KEYS_ROW_HEIGHT
		var focused := i == _keys_focus
		var waiting := _waiting_binding == i
		if focused:
			_draw_text(">", Vector2(KEYS_ARROW_X, y), 6.0, rect_arrow_color)
		_draw_text(str(entry["label"]), Vector2(KEYS_LABEL_X, y), 6.0, white if (focused or waiting) else light)
		var key_rect := Rect2(KEYS_KEYBOX_X, y - 16.0, KEYS_KEYBOX_W, 64.0)
		draw_rect(key_rect, Color.BLACK, true)
		if focused or waiting:
			draw_rect(key_rect, Color(0.10, 0.12, 0.15, 1.0), true)
		draw_rect(key_rect, white if (focused or waiting) else Color(0.42, 0.45, 0.50, 1.0), false, 2.0)
		var key_text := "PRESS A KEY" if waiting else GameSettings.key_label(GameSettings.get_action_key(str(entry["action"])))
		_draw_text(key_text, Vector2(KEYS_KEYBOX_X + 28.0, y), 6.0, white if (focused or waiting) else light)
	# Reserved fixed controls (never modifiable).
	_draw_text("PAUSE  ESC FIXED   CONFIRM  ENTER FIXED", Vector2(500.0, 1092.0), 4.0, dim)
	if _keys_focus == GameSettings.ACTIONS.size():
		_draw_text(">", Vector2(KEYS_ARROW_X, 1190.0), 7.0, white)
	_draw_text("BACK", Vector2(485.0, 1190.0), 7.0, white if _keys_focus == GameSettings.ACTIONS.size() else light)


func _draw_dust_field() -> void:
	var half := DUST_DOT_SIZE_PX * 0.5
	var start_x := fposmod(_dust_offset.x, DUST_SPACING_PX) - DUST_SPACING_PX
	var start_y := fposmod(_dust_offset.y, DUST_SPACING_PX) - DUST_SPACING_PX
	var x := start_x
	while x < size.x + DUST_SPACING_PX:
		var y := start_y
		while y < size.y + DUST_SPACING_PX:
			draw_rect(Rect2(x - half, y - half, DUST_DOT_SIZE_PX, DUST_DOT_SIZE_PX), GamePalette.GRAY_50)
			y += DUST_SPACING_PX
		x += DUST_SPACING_PX


func _draw_text(text: String, origin: Vector2, pixel_scale: float, color: Color) -> void:
	var cursor_x := origin.x
	for i in range(text.length()):
		var glyph: Array = GLYPHS.get(text[i].to_upper(), [])
		for row in range(glyph.size()):
			var bits: String = glyph[row]
			for col in range(bits.length()):
				if bits[col] == "1":
					draw_rect(Rect2(cursor_x + col * pixel_scale, origin.y + row * pixel_scale, pixel_scale, pixel_scale), color)
		cursor_x += CELL_ADVANCE * pixel_scale
