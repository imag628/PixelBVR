extends Control

## PixelBVR main menu — first structural version.
## Top-left: title + small version. Left: vertical button list.
## Solo, LAN 1v1, Aircrafts, Debug, Settings and Exit are available.

const TITLE := "PIXELBVR"
const BATTLE_SCENE := "res://scenes/main.tscn"
const MENU_CLICK_STREAM := preload("res://assets/audio/ui_menu_click.ogg")
const MENU_CLICK_VOLUME_DB := -5.0

const TITLE_ORIGIN := Vector2(400.0, 130.0)
const TITLE_SCALE := 15.0
const VERSION_ORIGIN := Vector2(408.0, 245.0)
const VERSION_SCALE := 4.0
## Android-only hidden gesture: five quick taps on the version label open the
## debug page directly. Kept well away from the menu button rows.
const VERSION_TAP_RECT := Rect2(330.0, 216.0, 460.0, 96.0)
const ANDROID_DEBUG_TAP_COUNT := 5
const ANDROID_DEBUG_TAP_WINDOW_MSEC := 3500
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
	{"id": "lan", "label": "LAN", "enabled": true},
	{"id": "aircrafts", "label": "AIRCRAFTS", "enabled": true},
	{"id": "debug", "label": "DEBUG", "enabled": true},
	{"id": "settings", "label": "SETTINGS", "enabled": true},
	{"id": "exit", "label": "EXIT", "enabled": true},
]
const DIFFICULTIES := ["ARCADE", "REALISTIC", "FULLSIM", "EXPOWER"]
enum Page { MAIN, SOLO, SETTINGS, KEYS, DEBUG, AIRCRAFTS, CONFIG, SOLO_AIRCRAFT, LAN, PVP, PVP_KEYS }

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
const LAN_NAME_EDIT_RECT := Rect2(485.0, 494.0, 760.0, 74.0)
const LAN_HOST_BTN := Rect2(485.0, 590.0, 760.0, 94.0)
const LAN_IP_EDIT_RECT := Rect2(485.0, 812.0, 500.0, 74.0)
const LAN_PORT_EDIT_RECT := Rect2(1010.0, 812.0, 235.0, 74.0)
const LAN_JOIN_BTN := Rect2(485.0, 920.0, 760.0, 94.0)
const LAN_BACK_BTN := Rect2(440.0, 1110.0, 300.0, 70.0)
const LAN_COL_LEFT_X := 485.0
const LAN_COL_RIGHT_X := 1350.0
const LAN_COL_W := 700.0

const SETTINGS_LABEL_X := 485.0
const SETTINGS_ARROW_X := 415.0
const SETTINGS_SLIDER_X0 := 485.0
const SETTINGS_SLIDER_X1 := 1485.0
const SETTINGS_SLIDER_Y := 610.0
const SETTINGS_DISPLAY_BUTTON := Rect2(485.0, 760.0, 520.0, 86.0)
const SETTINGS_TOUCH_TOGGLE := Rect2(1000.0, 884.0, 250.0, 68.0)
const SETTINGS_KEYS_BUTTON := Rect2(440.0, 1022.0, 900.0, 72.0)
const SETTINGS_LANGUAGE_BUTTON := Rect2(1000.0, 1134.0, 480.0, 68.0)
const SETTINGS_BACK_RECT := Rect2(440.0, 1290.0, 300.0, 70.0)
const KEYS_HEADER_Y := 430.0
const KEYS_LIST_START_Y := 492.0
const KEYS_ROW_HEIGHT := 66.0
const KEYS_ARROW_X := 430.0
const KEYS_LABEL_X := 500.0
const KEYS_KEYBOX_X := 1420.0
const KEYS_KEYBOX_W := 480.0
const KEYS_BACK_RECT := Rect2(440.0, 1160.0, 300.0, 70.0)
## Aircrafts browser: two independent vertical lists (aircraft / missiles).
const AIRCRAFTS_LEFT_X := 80.0
const AIRCRAFTS_RIGHT_X := 1320.0
const AIRCRAFTS_COL_W := 1160.0
const AIRCRAFTS_HEADER_Y := 390.0
const AIRCRAFTS_VIEW_TOP := 480.0
const AIRCRAFTS_VIEW_H := 760.0
const AIRCRAFTS_ITEM_H := 128.0
const AIRCRAFTS_ITEM_GAP := 24.0
const AIRCRAFTS_ITEM_STRIDE := AIRCRAFTS_ITEM_H + AIRCRAFTS_ITEM_GAP
const AIRCRAFTS_NAME_PAD_X := 44.0
const AIRCRAFTS_ACTION_W := 156.0
const AIRCRAFTS_ACTION_H := 56.0
const AIRCRAFTS_ACTION_GAP := 16.0
const AIRCRAFTS_ACTION_INSET_X := 28.0
const AIRCRAFTS_ACTION_NAME_GAP := 24.0
const AIRCRAFTS_WHEEL_STEP := 110.0
const AIRCRAFTS_BACK_RECT := Rect2(440.0, 1268.0, 520.0, 88.0)
## Generic aircraft picker shared by Solo, Debug, LAN and PvP selectors.
const AIRCRAFT_PICKER_TITLE := "SELECT AIRCRAFT"
const AIRCRAFT_PICKER_HINT := "CLICK AIRCRAFT TO SELECT   ·   ESC TO CANCEL"
const AIRCRAFTS_SWITCH_RECT := Rect2(2050.0, 1272.0, 430.0, 88.0)
## CONFIG editor: two-line parameter rows on the left, right-aligned value boxes.
const CONFIG_TITLE_ORIGIN := Vector2(80.0, 62.0)
const CONFIG_SUBTITLE_ORIGIN := Vector2(82.0, 140.0)
const CONFIG_VIEW_X := 80.0
const CONFIG_VIEW_W := 2400.0
const CONFIG_VIEW_TOP := 220.0
const CONFIG_VIEW_H := 990.0
const CONFIG_ROW_H := 90.0
const CONFIG_TEXT_X := 100.0
const CONFIG_VALUE_X := 1720.0
const CONFIG_VALUE_W := 760.0
const CONFIG_VALUE_H := 62.0
const CONFIG_BACK_RECT := Rect2(80.0, 1272.0, 320.0, 88.0)
const CONFIG_APPLY_RECT := Rect2(2090.0, 1272.0, 390.0, 88.0)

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
## SOLO page mode: "1v1" (existing) or "5v5" (replaces the old planned NvN).
var _solo_mode: String = "1v1"
var _pvp_hover: String = ""
var _pvp_key_waiting_player: int = -1
var _pvp_key_waiting_action: String = ""
var _pvp_key_hover_player: int = -1
var _pvp_key_hover_action: String = ""
var _pvp_key_hover_reset: bool = false
var _pvp_key_hover_back: bool = false
var _pvp_key_error: String = ""
var _lan_hover: String = ""
var _lan_status: String = ""
var _lan_ip_edit: LineEdit
var _lan_port_edit: LineEdit
var _lan_name_edit: LineEdit
var _lan_ipv4_cache: Array[String] = []
var _solo_pick_focus_list: int = 0
var _solo_pick_selected: Array[int] = [0, 0]
var _solo_pick_scrolls: Array[float] = [0.0, 0.0]
var _solo_pick_hover_list: int = -1
var _solo_pick_hover_index: int = -1
var _solo_pick_back_hover: bool = false
## Generic aircraft picker request. All entry points (Solo, Debug, LAN, PvP)
## use the same page; callers only supply the current value, target caption
## and the two callbacks that apply/cancel the choice.
var _aircraft_picker_current_id: String = ""
var _aircraft_picker_current_official: bool = true
var _aircraft_picker_allow_custom: bool = true
var _aircraft_picker_target_label: String = ""
var _aircraft_picker_on_chosen: Callable
var _aircraft_picker_on_cancel: Callable
var _settings_focus: int = 0
var _settings_dragging_volume: bool = false
var _keys_focus: int = 0
var _waiting_binding: int = -1
var _debug_focus: int = 0
var _debug_left_aircraft_id: String = GameConfig.DEFAULT_AIRCRAFT_ID
var _debug_right_aircraft_id: String = GameConfig.DEFAULT_AIRCRAFT_ID
var _debug_left_aircraft_official: bool = false
var _debug_right_aircraft_official: bool = false
var _debug_left_difficulty_index: int = 1
var _debug_right_difficulty_index: int = 1
var _debug_selected_mode: String = "ai_vs_ai"
var _aircrafts_focus_list: int = 0
var _aircrafts_selected: Array[int] = [0, 0]
var _aircrafts_scrolls: Array[float] = [0.0, 0.0]
var _aircrafts_dragging_list: int = -1
var _aircrafts_drag_start_y: float = 0.0
var _aircrafts_drag_start_scroll: float = 0.0
var _aircrafts_press_list: int = -1
var _aircrafts_press_index: int = -1
var _aircrafts_drag_moved: bool = false
var _aircrafts_back_hover: bool = false
var _aircrafts_switch_hover: bool = false
var _aircrafts_show_official: bool = false
var _aircrafts_action_hover: String = ""
var _aircrafts_action_hover_list: int = -1
var _aircrafts_action_hover_index: int = -1
var _aircrafts_pending_delete_list: int = -1
var _aircrafts_pending_delete_id: String = ""
var _config_list: int = 0
var _config_item_id: String = ""
var _config_official: bool = false
var _config_entries: Array[Dictionary] = []
var _config_selected_index: int = 0
var _config_scroll: float = 0.0
var _config_editing_index: int = -1
var _config_line_edit: LineEdit
var _config_status_text: String = ""
var _config_status_error: bool = false
var _config_dragging: bool = false
var _config_drag_start_y: float = 0.0
var _config_drag_start_scroll: float = 0.0
var _config_drag_moved: bool = false
var _config_back_hover: bool = false
var _config_apply_hover: bool = false
var _battle_start_pending: bool = false
var _pvp_start_pending: bool = false
var _exit_pending: bool = false
var _menu_click_player: AudioStreamPlayer
var _dust_offset: Vector2 = Vector2.ZERO
var _dust_velocity: Vector2 = Vector2.ZERO
var _dust_rng := RandomNumberGenerator.new()
var _android_version_taps: int = 0
var _android_version_tap_last_msec: int = -100000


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
	_debug_left_difficulty_index = _difficulty_index
	_debug_right_difficulty_index = _difficulty_index
	_dust_rng.randomize()
	_dust_offset = Vector2(
		_dust_rng.randf_range(0.0, DUST_SPACING_PX),
		_dust_rng.randf_range(0.0, DUST_SPACING_PX)
	)
	var angle := _dust_rng.randf_range(0.0, TAU)
	var speed := _dust_rng.randf_range(DUST_DRIFT_SPEED_MIN_PX_S, DUST_DRIFT_SPEED_MAX_PX_S)
	_dust_velocity = Vector2(cos(angle), sin(angle)) * speed
	_create_config_line_edit()
	_create_lan_line_edits()
	LanNetwork.state_changed.connect(_on_lan_state_changed)
	LanNetwork.lobby_changed.connect(_on_lan_state_changed)
	if PvpConfig.return_to_setup:
		PvpConfig.return_to_setup = false
		PvpConfig.ensure_selections()
		_enter_pvp()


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
		var item_id := str(item["id"])
		# Android now exposes LAN (INTERNET permission is set in the Android
		# export preset). Aircrafts stays PC-only.
		if _is_android_early_layout() and item_id == "aircrafts":
			continue
		if item_id == "debug" and not GameSettings.debug_mode:
			continue
		result.append(i)
	return result


func _is_android_early_layout() -> bool:
	return AndroidLayout.is_android_layout()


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


func _input(event: InputEvent) -> void:
	# Escape always leaves CONFIG directly, even while the inline LineEdit has
	# focus. Nothing is committed or written on this path.
	if _page == Page.CONFIG and event is InputEventKey and event.pressed and not event.echo:
		var key := int(event.keycode)
		var physical_key := int(event.physical_keycode)
		if key == KEY_ESCAPE or physical_key == KEY_ESCAPE:
			_config_exit_discard()
			get_viewport().set_input_as_handled()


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
		if _page == Page.PVP:
			if key == KEY_ESCAPE or key == KEY_BACKSPACE:
				_enter_solo()
			elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				_start_pvp()
			get_viewport().set_input_as_handled()
			return
		if _page == Page.PVP_KEYS:
			if not _pvp_key_waiting_action.is_empty():
				if key == KEY_ESCAPE or physical_key == KEY_ESCAPE:
					_pvp_key_waiting_action = ""
					_pvp_key_waiting_player = -1
					_pvp_key_error = ""
					queue_redraw()
				else:
					var candidate := physical_key if physical_key != 0 else key
					var error := PvpConfig.save_binding(_pvp_key_waiting_player, _pvp_key_waiting_action, candidate)
					if error.is_empty():
						_pvp_key_waiting_action = ""
						_pvp_key_waiting_player = -1
						_pvp_key_error = ""
						_play_menu_click()
					else:
						_pvp_key_error = error
					queue_redraw()
			elif key == KEY_ESCAPE or key == KEY_BACKSPACE:
				_return_to_pvp_setup()
			get_viewport().set_input_as_handled()
			return
		if _page == Page.DEBUG:
			if key == KEY_ESCAPE or key == KEY_BACKSPACE:
				_return_to_main()
			elif key == KEY_UP or key == KEY_W:
				_debug_move_focus(-1)
				queue_redraw()
			elif key == KEY_DOWN or key == KEY_S:
				_debug_move_focus(1)
				queue_redraw()
			elif key == KEY_LEFT or key == KEY_A:
				_debug_adjust(_debug_focus, -1)
			elif key == KEY_RIGHT or key == KEY_D:
				_debug_adjust(_debug_focus, 1)
			elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				_debug_activate()
			get_viewport().set_input_as_handled()
			return
		if _page == Page.SETTINGS:
			if key == KEY_ESCAPE or key == KEY_BACKSPACE:
				_return_to_main()
			elif key == KEY_UP or key == KEY_W:
				_settings_focus = maxi(0, _settings_focus - 1)
				queue_redraw()
			elif key == KEY_DOWN or key == KEY_S:
				_settings_focus = mini(5, _settings_focus + 1)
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
		if _page == Page.AIRCRAFTS:
			if key == KEY_ESCAPE or key == KEY_BACKSPACE:
				_return_to_main()
			elif key == KEY_UP or key == KEY_W:
				_aircrafts_move_selection(-1)
			elif key == KEY_DOWN or key == KEY_S:
				_aircrafts_move_selection(1)
			elif key == KEY_LEFT or key == KEY_A:
				_aircrafts_switch_list(-1)
			elif key == KEY_RIGHT or key == KEY_D:
				_aircrafts_switch_list(1)
			elif key == KEY_PAGEUP:
				_aircrafts_move_selection(-5)
			elif key == KEY_PAGEDOWN:
				_aircrafts_move_selection(5)
			elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				_aircrafts_open_selected_config()
			elif key == KEY_TAB:
				_aircrafts_toggle_page()
			get_viewport().set_input_as_handled()
			return
		if _page == Page.CONFIG:
			if _config_editing_index >= 0:
				# The inline LineEdit owns typing and Enter; Escape is handled in _input.
				return
			if key == KEY_ESCAPE or key == KEY_BACKSPACE:
				_config_exit_discard()
			elif key == KEY_UP or key == KEY_W:
				_config_move_selection(-1)
			elif key == KEY_DOWN or key == KEY_S:
				_config_move_selection(1)
			elif key == KEY_PAGEUP:
				_config_move_selection(-11)
			elif key == KEY_PAGEDOWN:
				_config_move_selection(11)
			elif key == KEY_HOME:
				_config_select_index(0)
			elif key == KEY_END:
				_config_select_index(_config_entries.size() - 1)
			elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				_config_activate_selected()
			get_viewport().set_input_as_handled()
			return
		if _page == Page.LAN:
			if key == KEY_ESCAPE or key == KEY_BACKSPACE:
				_lan_escape()
			get_viewport().set_input_as_handled()
			return
		if _page == Page.SOLO_AIRCRAFT:
			if key == KEY_ESCAPE or key == KEY_BACKSPACE:
				_close_solo_aircraft_picker()
			elif key == KEY_UP or key == KEY_W:
				_solo_pick_move(-1)
			elif key == KEY_DOWN or key == KEY_S:
				_solo_pick_move(1)
			elif key == KEY_LEFT or key == KEY_A:
				_solo_pick_switch_list(-1)
			elif key == KEY_RIGHT or key == KEY_D:
				_solo_pick_switch_list(1)
			elif key == KEY_PAGEUP:
				_solo_pick_move(-5)
			elif key == KEY_PAGEDOWN:
				_solo_pick_move(5)
			elif key == KEY_HOME:
				_solo_pick_select_index(0)
			elif key == KEY_END:
				_solo_pick_select_index(_solo_pick_item_count(_solo_pick_focus_list) - 1)
			elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				_solo_pick_choose_selected()
			get_viewport().set_input_as_handled()
			return
		if _page == Page.SOLO:
			if key == KEY_ESCAPE or key == KEY_BACKSPACE:
				_return_to_main()
			elif key == KEY_LEFT or key == KEY_A or key == KEY_RIGHT or key == KEY_D:
				_solo_mode = "5v5" if _solo_mode == "1v1" else "1v1"
				_play_menu_click()
				queue_redraw()
				get_viewport().set_input_as_handled()
				return
			elif key == KEY_UP or key == KEY_W:
				if _solo_mode == "1v1":
					_cycle_difficulty(-1)
			elif key == KEY_DOWN or key == KEY_S:
				if _solo_mode == "1v1":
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
	if _page == Page.CONFIG:
		_gui_input_config(event)
		return
	if _page == Page.LAN:
		_gui_input_lan(event)
		return
	if _page == Page.PVP:
		_gui_input_pvp(event)
		return
	if _page == Page.PVP_KEYS:
		_gui_input_pvp_keys(event)
		return
	if _page == Page.SOLO_AIRCRAFT:
		_gui_input_solo_aircraft(event)
		return
	if _page == Page.AIRCRAFTS:
		_gui_input_aircrafts(event)
		return
	if _page == Page.DEBUG:
		_gui_input_debug(event)
		return
	if _page == Page.SETTINGS:
		_gui_input_settings(event)
		return
	if _page == Page.KEYS:
		_gui_input_keys(event)
		return
	if _page == Page.SOLO:
		if event is InputEventMouseMotion:
			var hover := ""
			for mode_id in ["1v1", "5v5"]:
				if _solo_mode_rect(mode_id).has_point(event.position):
					hover = "mode_" + mode_id
					break
			for side in range(2):
				if side == 1 and _solo_mode == "5v5":
					continue
				if _solo_aircraft_rect(side).has_point(event.position):
					hover = "aircraft_%d" % side
					break
			for i in range(DIFFICULTIES.size()):
				if _solo_mode != "1v1":
					break
				if _solo_diff_rect(i).has_point(event.position):
					hover = "diff_%d" % i
					break
			if hover == "" and _solo_start_rect().has_point(event.position):
				hover = "start"
			elif hover == "" and _solo_back_rect().has_point(event.position):
				hover = "back"
			if hover == "" and not _is_android_early_layout() and _solo_pvp_rect().has_point(event.position):
				hover = "pvp"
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
			for side in range(2):
				if side == 1 and _solo_mode == "5v5":
					continue
				if _solo_aircraft_rect(side).has_point(event.position):
					_play_menu_click()
					_open_solo_aircraft_picker(side)
					get_viewport().set_input_as_handled()
					return
			for mode_id in ["1v1", "5v5"]:
				if _solo_mode_rect(mode_id).has_point(event.position):
					_solo_mode = mode_id
					_solo_hover = "mode_" + mode_id
					_play_menu_click()
					queue_redraw()
					get_viewport().set_input_as_handled()
					return
			if not _is_android_early_layout() and _solo_pvp_rect().has_point(event.position):
				_play_menu_click()
				_enter_pvp()
				get_viewport().set_input_as_handled()
				return
			for i in range(DIFFICULTIES.size()):
				if _solo_mode != "1v1":
					break
				if _solo_diff_rect(i).has_point(event.position):
					_set_difficulty_index(i)
					_solo_hover = "diff_%d" % i
					_play_menu_click()
					queue_redraw()
					get_viewport().set_input_as_handled()
					return
		return
	if _handle_android_debug_tap(event):
		get_viewport().set_input_as_handled()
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


func _handle_android_debug_tap(event: InputEvent) -> bool:
	## Android/Android-preview only. Five left-clicks from touch emulation on
	## the small version label within 3.5 s enable the session debug mode and
	## enter the Debug page directly. The PC Ctrl+Shift+D shortcut is untouched.
	if not _is_android_early_layout():
		return false
	if not (event is InputEventMouseButton):
		return false
	var button := event as InputEventMouseButton
	if not button.pressed or button.button_index != MOUSE_BUTTON_LEFT:
		return false
	if not VERSION_TAP_RECT.has_point(button.position):
		return false
	var now := Time.get_ticks_msec()
	if _android_version_taps == 0 or now - _android_version_tap_last_msec > ANDROID_DEBUG_TAP_WINDOW_MSEC:
		_android_version_taps = 0
	_android_version_tap_last_msec = now
	_android_version_taps += 1
	if _android_version_taps >= ANDROID_DEBUG_TAP_COUNT:
		_android_version_taps = 0
		GameSettings.debug_mode = true
		_play_menu_click()
		_enter_debug_page()
	return true


func _activate(index: int) -> void:
	if index < 0 or index >= ITEMS.size() or not bool(ITEMS[index]["enabled"]):
		return
	if not _visible_item_indices().has(index):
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
		"lan":
			_enter_lan_page()
		"settings":
			_enter_settings()
		"debug":
			_enter_debug_page()
		"aircrafts":
			_enter_aircrafts_page()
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
	_pvp_hover = ""
	queue_redraw()


func _enter_pvp() -> void:
	if _is_android_early_layout():
		return
	PvpConfig.ensure_selections()
	_page = Page.PVP
	_pvp_hover = ""
	queue_redraw()


func _return_to_main() -> void:
	_page = Page.MAIN
	_selected = 0
	_solo_hover = ""
	_pvp_hover = ""
	_settings_dragging_volume = false
	_waiting_binding = -1
	_debug_focus = 0
	_aircrafts_dragging_list = -1
	_aircrafts_back_hover = false
	_hide_config_editor()
	_sync_lan_edit_visibility()
	queue_redraw()


func _enter_settings() -> void:
	_page = Page.SETTINGS
	_settings_focus = 0
	_settings_dragging_volume = false
	queue_redraw()


func _enter_debug_page() -> void:
	if not GameSettings.debug_mode:
		return
	_page = Page.DEBUG
	_debug_focus = 0
	if _debug_selected_mode == "radar_test":
		_debug_focus = 1
	elif _debug_selected_mode == "new_classic_1v1":
		_debug_focus = 8
	_debug_left_difficulty_index = clampi(_debug_left_difficulty_index, 0, DIFFICULTIES.size() - 1)
	_debug_right_difficulty_index = clampi(_debug_right_difficulty_index, 0, DIFFICULTIES.size() - 1)
	queue_redraw()


func _enter_aircrafts_page() -> void:
	_page = Page.AIRCRAFTS
	_aircrafts_focus_list = 0
	_aircrafts_show_official = false
	_aircrafts_dragging_list = -1
	_aircrafts_back_hover = false
	_aircrafts_switch_hover = false
	_aircrafts_press_list = -1
	_aircrafts_press_index = -1
	_aircrafts_drag_moved = false
	_aircrafts_reset_action_hover()
	_aircrafts_reset_pending_delete()
	_hide_config_editor()
	for list in range(2):
		var count := _aircrafts_item_count(list)
		_aircrafts_selected[list] = clampi(_aircrafts_selected[list], 0, maxi(count - 1, 0))
		_aircrafts_scrolls[list] = clampf(_aircrafts_scrolls[list], 0.0, _aircrafts_max_scroll(list))
	queue_redraw()


func _aircrafts_ids(list: int) -> Array:
	if _aircrafts_show_official:
		return GameConfig.get_official_aircraft_ids() if list == 0 else GameConfig.get_official_missile_ids()
	var all_ids: Array = GameConfig.get_aircraft_ids() if list == 0 else GameConfig.get_missile_ids()
	var custom_ids: Array = []
	for raw_id in all_ids:
		var id := str(raw_id)
		# Official roster IDs belong to OFFICIAL even when the local copy has
		# different values. Only non-official IDs are deletable custom entries.
		var is_official_id := GameConfig.has_official_aircraft(id) if list == 0 else GameConfig.has_official_missile(id)
		if not is_official_id:
			custom_ids.append(raw_id)
	return custom_ids


func _aircrafts_entry(list: int, index: int) -> Dictionary:
	var ids: Array = _aircrafts_ids(list)
	if index < 0 or index >= ids.size():
		return {}
	var item_id := str(ids[index])
	if _aircrafts_show_official:
		return GameConfig.get_official_aircraft(item_id) if list == 0 else GameConfig.get_official_missile(item_id)
	return GameConfig.get_aircraft(item_id) if list == 0 else GameConfig.get_missile(item_id)


func _aircrafts_item_count(list: int) -> int:
	return _aircrafts_ids(list).size()


func _aircrafts_display_name(list: int, index: int) -> String:
	var ids: Array = _aircrafts_ids(list)
	if index < 0 or index >= ids.size():
		return ""
	var item_id := str(ids[index])
	var entry := _aircrafts_entry(list, index)
	var display_name := str(entry.get("display_name", "")).strip_edges()
	if display_name.is_empty():
		return item_id
	return display_name


func _aircrafts_view_rect(list: int) -> Rect2:
	return Rect2(AIRCRAFTS_LEFT_X if list == 0 else AIRCRAFTS_RIGHT_X, AIRCRAFTS_VIEW_TOP, AIRCRAFTS_COL_W, AIRCRAFTS_VIEW_H)


func _aircrafts_max_scroll(list: int) -> float:
	var count := _aircrafts_item_count(list)
	if count <= 0:
		return 0.0
	var content_height := float(count) * AIRCRAFTS_ITEM_H + float(count - 1) * AIRCRAFTS_ITEM_GAP
	return maxf(0.0, content_height - AIRCRAFTS_VIEW_H)


func _aircrafts_item_rect(list: int, index: int) -> Rect2:
	var view := _aircrafts_view_rect(list)
	return Rect2(view.position.x, view.position.y + float(index) * AIRCRAFTS_ITEM_STRIDE - _aircrafts_scrolls[list], view.size.x, AIRCRAFTS_ITEM_H)


func _aircrafts_list_at(position: Vector2) -> int:
	for list in range(2):
		if _aircrafts_view_rect(list).has_point(position):
			return list
	return -1


func _aircrafts_item_at(list: int, position: Vector2) -> int:
	var view := _aircrafts_view_rect(list)
	if not view.has_point(position):
		return -1
	for index in range(_aircrafts_item_count(list)):
		if _aircrafts_item_rect(list, index).has_point(position):
			return index
	return -1


func _aircrafts_scroll_by(list: int, delta: float) -> void:
	var old_scroll: float = _aircrafts_scrolls[list]
	var new_scroll := clampf(old_scroll + delta, 0.0, _aircrafts_max_scroll(list))
	if absf(new_scroll - old_scroll) > 0.001:
		_aircrafts_scrolls[list] = new_scroll
		queue_redraw()


func _aircrafts_ensure_visible(list: int, index: int) -> void:
	var top := float(index) * AIRCRAFTS_ITEM_STRIDE
	var bottom := top + AIRCRAFTS_ITEM_H
	var scroll: float = _aircrafts_scrolls[list]
	if top < scroll:
		scroll = top
	elif bottom > scroll + AIRCRAFTS_VIEW_H:
		scroll = bottom - AIRCRAFTS_VIEW_H
	_aircrafts_scrolls[list] = clampf(scroll, 0.0, _aircrafts_max_scroll(list))


func _aircrafts_move_selection(direction: int) -> void:
	var list := _aircrafts_focus_list
	var count := _aircrafts_item_count(list)
	if count <= 0:
		return
	var old_index: int = _aircrafts_selected[list]
	var new_index := clampi(old_index + direction, 0, count - 1)
	if new_index == old_index:
		return
	_aircrafts_selected[list] = new_index
	_aircrafts_ensure_visible(list, new_index)
	_aircrafts_reset_action_hover()
	_aircrafts_reset_pending_delete()
	_play_menu_click()
	queue_redraw()


func _aircrafts_switch_list(direction: int) -> void:
	var new_list := clampi(_aircrafts_focus_list + direction, 0, 1)
	if new_list == _aircrafts_focus_list:
		return
	_aircrafts_focus_list = new_list
	_aircrafts_reset_action_hover()
	_aircrafts_reset_pending_delete()
	_play_menu_click()
	queue_redraw()


func _aircrafts_open_selected_config() -> void:
	var list := _aircrafts_focus_list
	_aircrafts_open_config(list, _aircrafts_selected[list])


func _aircrafts_open_config(list: int, index: int) -> void:
	var ids: Array = _aircrafts_ids(list)
	if index < 0 or index >= ids.size():
		return
	_aircrafts_reset_action_hover()
	_aircrafts_reset_pending_delete()
	_play_menu_click()
	_enter_config_page(list, str(ids[index]), _aircrafts_show_official)


func _aircrafts_toggle_page() -> void:
	_aircrafts_show_official = not _aircrafts_show_official
	_aircrafts_dragging_list = -1
	_aircrafts_press_list = -1
	_aircrafts_press_index = -1
	_aircrafts_drag_moved = false
	_aircrafts_reset_action_hover()
	_aircrafts_reset_pending_delete()
	for list in range(2):
		var count := _aircrafts_item_count(list)
		_aircrafts_selected[list] = clampi(_aircrafts_selected[list], 0, maxi(count - 1, 0))
		_aircrafts_scrolls[list] = clampf(_aircrafts_scrolls[list], 0.0, _aircrafts_max_scroll(list))
	_play_menu_click()
	queue_redraw()


func _aircrafts_reset_pending_delete() -> void:
	_aircrafts_pending_delete_list = -1
	_aircrafts_pending_delete_id = ""


func _aircrafts_reset_action_hover() -> void:
	_aircrafts_action_hover = ""
	_aircrafts_action_hover_list = -1
	_aircrafts_action_hover_index = -1


func _aircrafts_action_rects(list: int, index: int) -> Dictionary:
	var result: Dictionary = {}
	if list != _aircrafts_focus_list or index < 0 or index != _aircrafts_selected[list]:
		return result
	var rect := _aircrafts_item_rect(list, index)
	var y := rect.position.y + (rect.size.y - AIRCRAFTS_ACTION_H) * 0.5
	var right := rect.end.x - AIRCRAFTS_ACTION_INSET_X
	result["copy"] = Rect2(right - AIRCRAFTS_ACTION_W, y, AIRCRAFTS_ACTION_W, AIRCRAFTS_ACTION_H)
	if not _aircrafts_show_official:
		result["delete"] = Rect2(right - AIRCRAFTS_ACTION_W * 2.0 - AIRCRAFTS_ACTION_GAP, y, AIRCRAFTS_ACTION_W, AIRCRAFTS_ACTION_H)
	return result


func _aircrafts_action_at(list: int, position: Vector2) -> String:
	if list < 0 or list > 1:
		return ""
	var rects := _aircrafts_action_rects(list, _aircrafts_selected[list])
	for action in rects.keys():
		if (rects[action] as Rect2).has_point(position):
			return str(action)
	return ""


func _aircrafts_update_hover_selection(position: Vector2) -> void:
	var list := _aircrafts_list_at(position)
	if list < 0:
		if _aircrafts_action_hover_list != -1 or not _aircrafts_action_hover.is_empty():
			_aircrafts_reset_action_hover()
			queue_redraw()
		return
	var index := _aircrafts_item_at(list, position)
	var changed := false
	if index >= 0 and (_aircrafts_focus_list != list or _aircrafts_selected[list] != index):
		_aircrafts_focus_list = list
		_aircrafts_selected[list] = index
		_aircrafts_reset_pending_delete()
		changed = true
	var action := _aircrafts_action_at(list, position) if index >= 0 else ""
	var action_list := list if not action.is_empty() else -1
	var action_index := index if not action.is_empty() else -1
	if (
		action != _aircrafts_action_hover
		or action_list != _aircrafts_action_hover_list
		or action_index != _aircrafts_action_hover_index
	):
		_aircrafts_action_hover = action
		_aircrafts_action_hover_list = action_list
		_aircrafts_action_hover_index = action_index
		changed = true
	if changed:
		queue_redraw()


func _after_custom_copy_created(list: int, new_id: String) -> void:
	_enter_config_page(list, new_id, false)
	_aircrafts_show_official = false
	_aircrafts_reset_pending_delete()
	_aircrafts_reset_action_hover()
	var ids: Array = _aircrafts_ids(list)
	var new_index := ids.find(new_id)
	if new_index >= 0:
		_aircrafts_focus_list = list
		_aircrafts_selected[list] = new_index
		_aircrafts_ensure_visible(list, new_index)
	_config_status_text = "CUSTOM COPY CREATED - EDIT AND APPLY"
	_config_status_error = false
	queue_redraw()


func _aircrafts_copy_entry(list: int, item_id: String) -> void:
	var result := ConfigEditor.copy_official_as_custom(list, item_id) if _aircrafts_show_official else ConfigEditor.copy_custom_as_custom(list, item_id)
	if not bool(result.get("ok", false)):
		return
	_after_custom_copy_created(list, str(result.get("id", "")))


func _aircrafts_handle_action(list: int, index: int, action: String) -> void:
	var ids: Array = _aircrafts_ids(list)
	if index < 0 or index >= ids.size():
		return
	var item_id := str(ids[index])
	if action == "copy":
		_aircrafts_copy_entry(list, item_id)
		return
	if action != "delete" or _aircrafts_show_official:
		return
	if _aircrafts_pending_delete_list == list and _aircrafts_pending_delete_id == item_id:
		_aircrafts_reset_pending_delete()
		var result := ConfigEditor.delete_custom_entry(list, item_id)
		if bool(result.get("ok", false)):
			var count := _aircrafts_item_count(list)
			_aircrafts_selected[list] = clampi(_aircrafts_selected[list], 0, maxi(count - 1, 0))
			_aircrafts_scrolls[list] = clampf(_aircrafts_scrolls[list], 0.0, _aircrafts_max_scroll(list))
			_aircrafts_reset_action_hover()
		queue_redraw()
		return
	_aircrafts_pending_delete_list = list
	_aircrafts_pending_delete_id = item_id
	_play_menu_click()
	queue_redraw()


func _gui_input_aircrafts(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _aircrafts_dragging_list >= 0:
			var list := _aircrafts_dragging_list
			var dy: float = float(event.position.y) - _aircrafts_drag_start_y
			if not _aircrafts_drag_moved and absf(dy) >= 8.0:
				_aircrafts_drag_moved = true
			if _aircrafts_drag_moved:
				var next_scroll := clampf(_aircrafts_drag_start_scroll - dy, 0.0, _aircrafts_max_scroll(list))
				if absf(next_scroll - _aircrafts_scrolls[list]) > 0.001:
					_aircrafts_scrolls[list] = next_scroll
					queue_redraw()
			return
		_aircrafts_update_hover_selection(event.position)
		var back_hover := AIRCRAFTS_BACK_RECT.has_point(event.position)
		var switch_hover := AIRCRAFTS_SWITCH_RECT.has_point(event.position)
		if back_hover != _aircrafts_back_hover or switch_hover != _aircrafts_switch_hover:
			_aircrafts_back_hover = back_hover
			_aircrafts_switch_hover = switch_hover
			queue_redraw()
		return
	if not (event is InputEventMouseButton):
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if AIRCRAFTS_BACK_RECT.has_point(event.position):
				_play_menu_click()
				_return_to_main()
				get_viewport().set_input_as_handled()
				return
			if AIRCRAFTS_SWITCH_RECT.has_point(event.position):
				_aircrafts_toggle_page()
				get_viewport().set_input_as_handled()
				return
			var list := _aircrafts_list_at(event.position)
			if list < 0:
				return
			var clicked := _aircrafts_item_at(list, event.position)
			if clicked >= 0 and clicked == _aircrafts_selected[list]:
				var action := _aircrafts_action_at(list, event.position)
				if not action.is_empty():
					_aircrafts_handle_action(list, clicked, action)
					get_viewport().set_input_as_handled()
					return
			_aircrafts_focus_list = list
			if clicked >= 0 and clicked != _aircrafts_selected[list]:
				_aircrafts_selected[list] = clicked
				_aircrafts_reset_pending_delete()
			_aircrafts_reset_pending_delete()
			_aircrafts_reset_action_hover()
			_aircrafts_dragging_list = list
			_aircrafts_press_list = list
			_aircrafts_press_index = clicked
			_aircrafts_drag_moved = false
			_aircrafts_drag_start_y = float(event.position.y)
			_aircrafts_drag_start_scroll = _aircrafts_scrolls[list]
			_aircrafts_back_hover = false
			_aircrafts_switch_hover = false
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif _aircrafts_dragging_list >= 0:
			var was_moved := _aircrafts_drag_moved
			var press_list := _aircrafts_press_list
			var press_index := _aircrafts_press_index
			_aircrafts_dragging_list = -1
			_aircrafts_drag_moved = false
			_aircrafts_press_list = -1
			_aircrafts_press_index = -1
			if not was_moved and press_list >= 0 and press_index >= 0:
				_aircrafts_open_config(press_list, press_index)
			else:
				queue_redraw()
			get_viewport().set_input_as_handled()
	elif event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		var list := _aircrafts_list_at(event.position)
		if list < 0:
			return
		_aircrafts_focus_list = list
		var direction := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
		_aircrafts_scroll_by(list, direction * AIRCRAFTS_WHEEL_STEP * maxf(float(event.factor), 1.0))
		queue_redraw()
		get_viewport().set_input_as_handled()


func _create_config_line_edit() -> void:
	_config_line_edit = LineEdit.new()
	_config_line_edit.name = "ConfigValueEdit"
	_config_line_edit.visible = false
	_config_line_edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_config_line_edit.select_all_on_focus = true
	_config_line_edit.max_length = 512
	_config_line_edit.mouse_filter = Control.MOUSE_FILTER_STOP
	_config_line_edit.add_theme_font_override("font", UiFont.font())
	_config_line_edit.add_theme_font_size_override("font_size", UiFont.pixel_size(3.5))
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.045, 0.06, 1.0)
	style.border_color = white
	style.set_border_width_all(3)
	style.set_content_margin(SIDE_LEFT, 18.0)
	style.set_content_margin(SIDE_RIGHT, 18.0)
	style.set_content_margin(SIDE_TOP, 0.0)
	style.set_content_margin(SIDE_BOTTOM, 0.0)
	_config_line_edit.add_theme_stylebox_override("normal", style)
	_config_line_edit.add_theme_stylebox_override("focus", style)
	_config_line_edit.add_theme_color_override("font_color", white)
	_config_line_edit.add_theme_color_override("font_selected_color", white)
	_config_line_edit.add_theme_color_override("caret_color", white)
	_config_line_edit.add_theme_color_override("selection_color", Color(0.25, 0.30, 0.38, 1.0))
	_config_line_edit.text_submitted.connect(_on_config_text_submitted)
	add_child(_config_line_edit)


func _hide_config_editor() -> void:
	if _config_line_edit != null:
		_config_line_edit.visible = false
		_config_line_edit.release_focus()
	_config_editing_index = -1
	_config_dragging = false


func _make_lan_line_edit(edit_name: String, initial: String, max_length: int, rect: Rect2) -> LineEdit:
	var edit := LineEdit.new()
	edit.name = edit_name
	edit.visible = false
	edit.text = initial
	edit.max_length = max_length
	edit.position = rect.position
	edit.size = rect.size
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.select_all_on_focus = true
	edit.mouse_filter = Control.MOUSE_FILTER_STOP
	edit.add_theme_font_override("font", UiFont.font())
	edit.add_theme_font_size_override("font_size", UiFont.pixel_size(4.0))
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.045, 0.06, 1.0)
	style.border_color = Color(0.45, 0.48, 0.54, 1.0)
	style.set_border_width_all(2)
	style.set_content_margin(SIDE_LEFT, 14.0)
	style.set_content_margin(SIDE_RIGHT, 14.0)
	style.set_content_margin(SIDE_TOP, 0.0)
	style.set_content_margin(SIDE_BOTTOM, 0.0)
	var focus_style := style.duplicate()
	focus_style.border_color = white
	focus_style.set_border_width_all(3)
	edit.add_theme_stylebox_override("normal", style)
	edit.add_theme_stylebox_override("focus", focus_style)
	edit.add_theme_stylebox_override("read_only", style)
	edit.add_theme_color_override("font_color", white)
	edit.add_theme_color_override("font_selected_color", white)
	edit.add_theme_color_override("font_placeholder_color", Color(0.45, 0.48, 0.54, 1.0))
	edit.add_theme_color_override("caret_color", white)
	edit.add_theme_color_override("selection_color", Color(0.25, 0.30, 0.38, 1.0))
	return edit


func _create_lan_line_edits() -> void:
	_lan_name_edit = _make_lan_line_edit("LanNameEdit", LanNetwork.local_name, LanNetwork.MAX_NAME_LENGTH, LAN_NAME_EDIT_RECT)
	_lan_name_edit.placeholder_text = Loc.t("YOUR NAME")
	_lan_name_edit.text_submitted.connect(_on_lan_line_submitted.bind(2))
	add_child(_lan_name_edit)
	_lan_ip_edit = _make_lan_line_edit("LanHostIpEdit", "127.0.0.1", 64, LAN_IP_EDIT_RECT)
	_lan_ip_edit.placeholder_text = "127.0.0.1"
	_lan_ip_edit.text_submitted.connect(_on_lan_line_submitted.bind(0))
	add_child(_lan_ip_edit)
	_lan_port_edit = _make_lan_line_edit("LanPortEdit", str(LanNetwork.DEFAULT_PORT), 5, LAN_PORT_EDIT_RECT)
	_lan_port_edit.placeholder_text = "7777"
	_lan_port_edit.text_submitted.connect(_on_lan_line_submitted.bind(1))
	add_child(_lan_port_edit)


func _sync_lan_edit_visibility() -> void:
	var show_setup := _page == Page.LAN and LanNetwork.phase == LanNetwork.Phase.IDLE
	if _lan_ip_edit != null:
		_lan_ip_edit.visible = show_setup
		if not show_setup:
			_lan_ip_edit.release_focus()
	if _lan_port_edit != null:
		_lan_port_edit.visible = show_setup
		if not show_setup:
			_lan_port_edit.release_focus()
	if _lan_name_edit != null:
		_lan_name_edit.visible = show_setup
		if not show_setup:
			_lan_name_edit.release_focus()


func _on_lan_state_changed() -> void:
	if _lan_ipv4_cache.is_empty():
		_lan_ipv4_cache = LanNetwork.get_local_ipv4_addresses()
	_sync_lan_edit_visibility()
	queue_redraw()


func _enter_config_page(list: int, item_id: String, source_official: bool = false) -> void:
	_hide_config_editor()
	var item: Dictionary
	if source_official:
		item = GameConfig.get_official_aircraft(item_id) if list == 0 else GameConfig.get_official_missile(item_id)
	else:
		item = GameConfig.get_aircraft(item_id) if list == 0 else GameConfig.get_missile(item_id)
	_config_list = list
	_config_item_id = item_id
	_config_official = source_official or (GameConfig.is_official_aircraft(item_id) if list == 0 else GameConfig.is_official_missile(item_id))
	_config_entries = ConfigEditor.build_entries(list, item)
	_config_selected_index = 0
	_config_scroll = 0.0
	_config_status_text = ""
	_config_status_error = false
	_config_back_hover = false
	_config_apply_hover = false
	_config_revalidate()
	_page = Page.CONFIG
	queue_redraw()


func _config_view_rect() -> Rect2:
	return Rect2(CONFIG_VIEW_X, CONFIG_VIEW_TOP, CONFIG_VIEW_W, CONFIG_VIEW_H)


func _config_max_scroll() -> float:
	return maxf(0.0, float(_config_entries.size()) * CONFIG_ROW_H - CONFIG_VIEW_H)


func _config_row_rect(index: int) -> Rect2:
	return Rect2(CONFIG_VIEW_X, CONFIG_VIEW_TOP + float(index) * CONFIG_ROW_H - _config_scroll, CONFIG_VIEW_W, CONFIG_ROW_H)


func _config_value_box_rect(index: int) -> Rect2:
	var row := _config_row_rect(index)
	return Rect2(CONFIG_VALUE_X, row.position.y + (CONFIG_ROW_H - CONFIG_VALUE_H) * 0.5, CONFIG_VALUE_W, CONFIG_VALUE_H)


func _config_visible_row_at(position: Vector2) -> int:
	if not _config_view_rect().has_point(position):
		return -1
	var content_y := position.y - CONFIG_VIEW_TOP + _config_scroll
	if content_y < 0.0:
		return -1
	var index := int(floor(content_y / CONFIG_ROW_H))
	if index < 0 or index >= _config_entries.size():
		return -1
	var row := _config_row_rect(index)
	if row.position.y < CONFIG_VIEW_TOP - 0.01 or row.end.y > CONFIG_VIEW_TOP + CONFIG_VIEW_H + 0.01:
		return -1
	return index


func _config_ensure_visible(index: int) -> void:
	if index < 0 or index >= _config_entries.size():
		return
	var top := float(index) * CONFIG_ROW_H
	var bottom := top + CONFIG_ROW_H
	var scroll := _config_scroll
	if top < scroll:
		scroll = top
	elif bottom > scroll + CONFIG_VIEW_H:
		scroll = bottom - CONFIG_VIEW_H
	_config_scroll = clampf(scroll, 0.0, _config_max_scroll())


func _config_select_index(index: int) -> void:
	if _config_entries.is_empty():
		return
	var new_index := clampi(index, 0, _config_entries.size() - 1)
	if new_index == _config_selected_index:
		return
	_config_selected_index = new_index
	_config_ensure_visible(new_index)
	_play_menu_click()
	queue_redraw()


func _config_move_selection(direction: int) -> void:
	_config_select_index(_config_selected_index + direction)


func _config_snap_scroll() -> void:
	_config_scroll = clampf(round(_config_scroll / CONFIG_ROW_H) * CONFIG_ROW_H, 0.0, _config_max_scroll())


func _config_display_name() -> String:
	for entry in _config_entries:
		if str(entry.get("path", "")) == "display_name":
			var text := str(entry.get("text", "")).strip_edges()
			if not text.is_empty():
				return text
	return _config_item_id


func _config_subtitle() -> String:
	var type_name := "AIRCRAFT" if _config_list == 0 else "MISSILE"
	var kind_name := "OFFICIAL" if _config_official else "CUSTOM"
	return Loc.t("%s   /   %s   /   %d PARAMETERS   /   %s", [Loc.t(type_name), _config_item_id, _config_entries.size(), Loc.t(kind_name)])


func _config_revalidate() -> Dictionary:
	var result := ConfigEditor.validate_all(_config_list, _config_entries)
	if not bool(result.get("ok", false)):
		_config_status_text = str(result.get("message", "INVALID INPUT"))
		_config_status_error = true
	elif _config_status_error:
		_config_status_text = ""
		_config_status_error = false
	return result


func _on_config_text_submitted(_text: String) -> void:
	_config_commit_edit()
	get_viewport().set_input_as_handled()


func _config_commit_edit() -> void:
	if _config_editing_index < 0:
		return
	var index := _config_editing_index
	_config_editing_index = -1
	if _config_line_edit != null and index >= 0 and index < _config_entries.size():
		_config_entries[index]["text"] = _config_line_edit.text.strip_edges()
		_config_line_edit.visible = false
		_config_line_edit.release_focus()
	_config_revalidate()
	queue_redraw()


func _config_begin_edit(index: int) -> void:
	if index < 0 or index >= _config_entries.size():
		return
	var entry: Dictionary = _config_entries[index]
	var kind := str(entry.get("kind", "float"))
	_play_menu_click()
	_config_selected_index = index
	_config_status_text = ""
	_config_status_error = false
	if _config_official:
		_config_status_text = "OFFICIAL PRESET IS READ ONLY - COPY AS CUSTOM TO EDIT"
		queue_redraw()
		return
	if kind == "readonly":
		_config_status_text = "ID IS READ ONLY"
		queue_redraw()
		return
	if _config_editing_index >= 0:
		_config_commit_edit()
	_config_ensure_visible(index)
	if kind == "bool":
		entry["text"] = "false" if str(entry.get("text", "true")).to_lower() == "true" else "true"
		_config_revalidate()
		queue_redraw()
		return
	var rect := _config_value_box_rect(index)
	_config_line_edit.position = rect.position
	_config_line_edit.size = rect.size
	_config_line_edit.text = str(entry.get("text", ""))
	_config_line_edit.visible = true
	_config_editing_index = index
	_config_line_edit.grab_focus()
	_config_line_edit.select_all()
	queue_redraw()


func _config_activate_selected() -> void:
	_config_begin_edit(_config_selected_index)


func _config_exit_discard() -> void:
	_hide_config_editor()
	_config_entries.clear()
	_config_status_text = ""
	_config_status_error = false
	_config_back_hover = false
	_config_apply_hover = false
	_page = Page.AIRCRAFTS
	queue_redraw()


func _config_apply() -> void:
	if _config_official:
		_config_copy_official_to_custom()
		return
	if _config_editing_index >= 0:
		_config_commit_edit()
	var result := ConfigEditor.apply(_config_list, _config_item_id, _config_entries)
	if not bool(result.get("ok", false)):
		_config_status_text = str(result.get("message", "APPLY FAILED"))
		_config_status_error = true
		var invalid_index := int(result.get("index", -1))
		if invalid_index >= 0 and invalid_index < _config_entries.size():
			_config_selected_index = invalid_index
			_config_ensure_visible(invalid_index)
		queue_redraw()
		return
	if bool(result.get("changed", false)):
		var item: Dictionary = GameConfig.get_aircraft(_config_item_id) if _config_list == 0 else GameConfig.get_missile(_config_item_id)
		_config_entries = ConfigEditor.build_entries(_config_list, item)
		_config_selected_index = clampi(_config_selected_index, 0, maxi(_config_entries.size() - 1, 0))
		_config_snap_scroll()
		_config_status_text = "APPLIED"
		_config_status_error = false
	else:
		_config_status_text = str(result.get("message", "NO CHANGES"))
		_config_status_error = false
	queue_redraw()


func _config_copy_official_to_custom() -> void:
	if not _config_official:
		return
	var result := ConfigEditor.copy_official_as_custom(_config_list, _config_item_id)
	if not bool(result.get("ok", false)):
		_config_status_text = str(result.get("message", "COPY FAILED"))
		_config_status_error = true
		queue_redraw()
		return
	var new_id := str(result.get("id", ""))
	_enter_config_page(_config_list, new_id, false)
	_aircrafts_show_official = false
	var list := _config_list
	var ids: Array = _aircrafts_ids(list)
	var new_index := ids.find(new_id)
	if new_index >= 0:
		_aircrafts_focus_list = list
		_aircrafts_selected[list] = new_index
		_aircrafts_ensure_visible(list, new_index)
	_config_status_text = "CUSTOM COPY CREATED - EDIT AND APPLY"
	_config_status_error = false
	queue_redraw()


func _gui_input_config(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _config_dragging:
			var dy: float = float(event.position.y) - _config_drag_start_y
			if not _config_drag_moved and absf(dy) >= 8.0:
				_config_drag_moved = true
			if _config_drag_moved:
				_config_scroll = clampf(_config_drag_start_scroll - dy, 0.0, _config_max_scroll())
				queue_redraw()
			return
		var back_hover := CONFIG_BACK_RECT.has_point(event.position)
		var apply_hover := CONFIG_APPLY_RECT.has_point(event.position)
		if back_hover != _config_back_hover or apply_hover != _config_apply_hover:
			_config_back_hover = back_hover
			_config_apply_hover = apply_hover
			queue_redraw()
		return
	if not (event is InputEventMouseButton):
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if CONFIG_BACK_RECT.has_point(event.position):
				_play_menu_click()
				_config_exit_discard()
				get_viewport().set_input_as_handled()
				return
			if CONFIG_APPLY_RECT.has_point(event.position):
				_play_menu_click()
				_config_apply()
				get_viewport().set_input_as_handled()
				return
			var index := _config_visible_row_at(event.position)
			if index < 0:
				if _config_editing_index >= 0:
					_config_commit_edit()
				return
			if _config_value_box_rect(index).has_point(event.position):
				_config_begin_edit(index)
				get_viewport().set_input_as_handled()
				return
			if _config_editing_index >= 0:
				_config_commit_edit()
			_config_selected_index = index
			_config_dragging = true
			_config_drag_start_y = float(event.position.y)
			_config_drag_start_scroll = _config_scroll
			_config_drag_moved = false
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif _config_dragging:
			_config_dragging = false
			if _config_drag_moved:
				_config_snap_scroll()
			_config_drag_moved = false
			queue_redraw()
			get_viewport().set_input_as_handled()
	elif event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		if not _config_view_rect().has_point(event.position):
			return
		if _config_editing_index >= 0:
			_config_commit_edit()
		var direction := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
		var rows := direction * 3.0 * maxf(float(event.factor), 1.0)
		_config_scroll = clampf(round(_config_scroll / CONFIG_ROW_H) * CONFIG_ROW_H + rows * CONFIG_ROW_H, 0.0, _config_max_scroll())
		queue_redraw()
		get_viewport().set_input_as_handled()


func _debug_ai_rect() -> Rect2:
	return Rect2(440.0, 456.0, 760.0, 104.0)


func _debug_new_classic_rect() -> Rect2:
	return Rect2(440.0, 572.0, 760.0, 104.0)


func _debug_radar_rect() -> Rect2:
	return Rect2(440.0, 688.0, 760.0, 104.0)


func _debug_back_rect() -> Rect2:
	return Rect2(440.0, 864.0, 500.0, 76.0)


func _debug_aircraft_name(side: int) -> String:
	var id := _debug_left_aircraft_id if side == 0 else _debug_right_aircraft_id
	var official := _debug_left_aircraft_official if side == 0 else _debug_right_aircraft_official
	var aircraft := GameConfig.get_official_aircraft(id) if official else GameConfig.get_aircraft(id)
	if aircraft.is_empty():
		aircraft = GameConfig.get_aircraft(id) if official else GameConfig.get_official_aircraft(id)
	var display := str(aircraft.get("display_name", id)).strip_edges()
	return (display if not display.is_empty() else id).to_upper()


func _debug_col_x(side: int) -> float:
	return 1280.0 if side == 0 else 1870.0


func _debug_aircraft_rect(side: int) -> Rect2:
	return Rect2(_debug_col_x(side), 590.0, 520.0, 70.0)


func _debug_difficulty_rect(side: int) -> Rect2:
	return Rect2(_debug_col_x(side), 720.0, 520.0, 70.0)


func _debug_is_radar_mode() -> bool:
	return _debug_selected_mode == "radar_test"


func _debug_slot_disabled(slot: int) -> bool:
	# RADAR TEST targets have no AI, so difficulty is not applicable and its
	# rows are hidden. Keep the historical slot numbers for AI VS AI.
	if _debug_is_radar_mode():
		return slot == 3 or slot == 5
	if _debug_selected_mode == "new_classic_1v1":
		# The left side is the human player; only the right-side enemy AI has a
		# difficulty choice.
		return slot == 3
	return false


func _debug_move_focus(step: int) -> void:
	var slot := _debug_focus
	for _i in range(10):
		slot = posmod(slot + step, 9)
		if not _debug_slot_disabled(slot):
			_debug_focus = slot
			return


func _debug_clamp_focus() -> void:
	if _debug_focus == 3 and _debug_slot_disabled(3):
		_debug_focus = 2
	elif _debug_focus == 5 and _debug_slot_disabled(5):
		_debug_focus = 4


func _debug_slot_at(position: Vector2) -> int:
	if _debug_ai_rect().has_point(position):
		return 0
	if _debug_radar_rect().has_point(position):
		return 1
	if _debug_new_classic_rect().has_point(position):
		return 8
	if _debug_aircraft_rect(0).has_point(position):
		return 2
	if not _debug_slot_disabled(3) and _debug_difficulty_rect(0).has_point(position):
		return 3
	if _debug_aircraft_rect(1).has_point(position):
		return 4
	if not _debug_slot_disabled(5) and _debug_difficulty_rect(1).has_point(position):
		return 5
	if _solo_start_rect().has_point(position):
		return 6
	if _debug_back_rect().has_point(position):
		return 7
	return -1


func _debug_adjust(focus: int, direction: int) -> void:
	if focus == 3 or focus == 5:
		if _debug_slot_disabled(focus):
			return
		if focus == 3:
			_debug_left_difficulty_index = posmod(_debug_left_difficulty_index + direction, DIFFICULTIES.size())
		else:
			_debug_right_difficulty_index = posmod(_debug_right_difficulty_index + direction, DIFFICULTIES.size())
		_play_menu_click()
		queue_redraw()


func _gui_input_debug(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hovered := _debug_slot_at(event.position)
		if hovered >= 0 and _debug_focus != hovered:
			_debug_focus = hovered
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var hit := _debug_slot_at(event.position)
		if hit < 0:
			return
		_debug_focus = hit
		if hit == 2 or hit == 4:
			_play_menu_click()
			_open_solo_aircraft_picker(0 if hit == 2 else 1, 1)
		elif hit == 3 or hit == 5:
			var rect := _debug_difficulty_rect(0 if hit == 3 else 1)
			var rel_x: float = float(event.position.x) - rect.position.x
			if rel_x < 70.0:
				_debug_adjust(hit, -1)
			elif rel_x > rect.size.x - 70.0:
				_debug_adjust(hit, 1)
			else:
				_play_menu_click()
		elif hit == 6 or hit == 7:
			_debug_activate()
		elif hit == 0 or hit == 1 or hit == 8:
			_debug_selected_mode = "ai_vs_ai" if hit == 0 else "radar_test"
			if hit == 8:
				_debug_selected_mode = "new_classic_1v1"
			_debug_clamp_focus()
			_play_menu_click()
			queue_redraw()
		else:
			_play_menu_click()
		get_viewport().set_input_as_handled()


func _debug_activate() -> void:
	match _debug_focus:
		0:
			_play_menu_click()
			_debug_selected_mode = "ai_vs_ai"
			_debug_focus = 2
			queue_redraw()
		1:
			_play_menu_click()
			_debug_selected_mode = "radar_test"
			_debug_focus = 2
			_debug_clamp_focus()
			queue_redraw()
		8:
			_play_menu_click()
			_debug_selected_mode = "new_classic_1v1"
			_debug_focus = 2
			_debug_clamp_focus()
			queue_redraw()
		2, 4:
			_play_menu_click()
			_open_solo_aircraft_picker(0 if _debug_focus == 2 else 1, 1)
		3, 5:
			_debug_adjust(_debug_focus, 1)
		6:
			_play_menu_click()
			if _debug_selected_mode == "new_classic_1v1":
				_start_new_mechanics_classic()
			elif _debug_selected_mode == "radar_test":
				_start_radar_test()
			else:
				_start_ai_vs_ai()
		7:
			_play_menu_click()
			_return_to_main()
		_:
			_start_ai_vs_ai()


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
	if SETTINGS_LANGUAGE_BUTTON.has_point(position):
		return 4
	if SETTINGS_BACK_RECT.has_point(position):
		return 5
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
	elif _settings_focus == 4:
		_toggle_language()


func _settings_activate() -> void:
	match _settings_focus:
		1:
			_toggle_fullscreen()
		2:
			_toggle_touch_mode()
		3:
			_enter_keybindings()
		4:
			_toggle_language()
		5:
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


func _toggle_language() -> void:
	_play_menu_click()
	var next_language := "en" if Loc.get_language() == "zh_CN" else "zh_CN"
	GameSettings.set_ui_language(next_language)
	if _lan_name_edit != null:
		_lan_name_edit.placeholder_text = Loc.t("YOUR NAME")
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
	if _solo_mode == "5v5":
		_play_menu_click()
		GameConfig.ai_vs_ai_mode = false
		GameConfig.radar_test_mode = false
		GameConfig.new_mechanics_classic_mode = false
		GameConfig.five_v_five_mode = true
		# AI aircraft and difficulty are re-rolled every match; do not overwrite
		# the remembered Classic 1v1 difficulty.
		_begin_battle(_difficulty_index, false)
		return
	_play_menu_click()
	GameConfig.ai_vs_ai_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.new_mechanics_classic_mode = true
	GameConfig.five_v_five_mode = false
	_begin_battle(_difficulty_index)


func _pick_random_aircraft_ids() -> void:
	## Each side independently picks an official aircraft id. Official battle
	## aliases also carry the canonical official missile loadout.
	var ids := GameConfig.get_official_aircraft_ids()
	var use_official := not ids.is_empty()
	if not use_official:
		ids = GameConfig.get_aircraft_ids()
	var player_id := GameConfig.DEFAULT_AIRCRAFT_ID
	var ai_id := GameConfig.DEFAULT_AIRCRAFT_ID
	if not ids.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		player_id = str(ids[rng.randi_range(0, ids.size() - 1)])
		ai_id = str(ids[rng.randi_range(0, ids.size() - 1)])
	GameConfig.selected_player_aircraft_id = player_id
	GameConfig.selected_ai_aircraft_id = ai_id
	GameConfig.selected_player_aircraft_official = use_official
	GameConfig.selected_ai_aircraft_official = use_official


func _start_quickstart() -> void:
	## Main menu Quickstart: straight into Classic 1v1. Each side independently
	## picks a random official aircraft; AI difficulty follows the last saved
	## Classic 1v1 choice.
	if _battle_start_pending:
		return
	GameConfig.ai_vs_ai_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.new_mechanics_classic_mode = true
	GameConfig.five_v_five_mode = false
	_pick_random_aircraft_ids()
	_difficulty_index = clampi(GameSettings.last_classic_1v1_difficulty_index, 0, DIFFICULTIES.size() - 1)
	_begin_battle(_difficulty_index)


func _start_ai_vs_ai() -> void:
	## Debug → AI VS AI: both sides are controlled by the same AI controller.
	## Aircraft and difficulty are chosen independently for each side on the
	## Debug page right panel. This does not overwrite the last Classic 1v1
	## difficulty remembered for Quickstart.
	if _battle_start_pending:
		return
	GameConfig.ai_vs_ai_mode = true
	GameConfig.radar_test_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameConfig.five_v_five_mode = false
	GameConfig.selected_player_aircraft_id = _debug_left_aircraft_id
	GameConfig.selected_ai_aircraft_id = _debug_right_aircraft_id
	GameConfig.selected_player_aircraft_official = _debug_left_aircraft_official
	GameConfig.selected_ai_aircraft_official = _debug_right_aircraft_official
	GameConfig.selected_player_ai_difficulty_index = clampi(_debug_left_difficulty_index, 0, 3)
	_begin_battle(clampi(_debug_right_difficulty_index, 0, 3), false)


func _start_radar_test() -> void:
	## Debug → RADAR TEST: the human player is on the left; three straight
	## 700 km/h no-AI cruise targets are on the right. The new player radar is
	## mounted only in this debug battle.
	if _battle_start_pending:
		return
	GameConfig.ai_vs_ai_mode = false
	GameConfig.radar_test_mode = true
	GameConfig.new_mechanics_classic_mode = false
	GameConfig.five_v_five_mode = false
	GameConfig.selected_player_aircraft_id = _debug_left_aircraft_id
	GameConfig.selected_ai_aircraft_id = _debug_right_aircraft_id
	GameConfig.selected_player_aircraft_official = _debug_left_aircraft_official
	GameConfig.selected_ai_aircraft_official = _debug_right_aircraft_official
	GameConfig.selected_player_ai_difficulty_index = clampi(_debug_left_difficulty_index, 0, 3)
	_begin_battle(clampi(_debug_right_difficulty_index, 0, 3), false)


func _start_new_mechanics_classic() -> void:
	## Debug -> NEW CLASSIC: Classic 1v1 (human player left, enemy AI right,
	## classic spawn/settlement) with the new radar + new AI. Formal Classic
	## now defaults to this same path; this Debug entry is kept as a direct
	## test shortcut.
	if _battle_start_pending:
		return
	GameConfig.ai_vs_ai_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.new_mechanics_classic_mode = true
	GameConfig.five_v_five_mode = false
	GameConfig.selected_player_aircraft_id = _debug_left_aircraft_id
	GameConfig.selected_ai_aircraft_id = _debug_right_aircraft_id
	GameConfig.selected_player_aircraft_official = _debug_left_aircraft_official
	GameConfig.selected_ai_aircraft_official = _debug_right_aircraft_official
	GameConfig.selected_player_ai_difficulty_index = clampi(_debug_left_difficulty_index, 0, 3)
	_begin_battle(clampi(_debug_right_difficulty_index, 0, 3), false)


func _begin_battle(difficulty_index: int, record_classic_difficulty: bool = true) -> void:
	if _battle_start_pending:
		return
	_battle_start_pending = true
	GameConfig.selected_ai_difficulty_index = clampi(difficulty_index, 0, DIFFICULTIES.size() - 1)
	if record_classic_difficulty:
		_difficulty_index = clampi(difficulty_index, 0, DIFFICULTIES.size() - 1)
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


func _solo_pvp_rect() -> Rect2:
	return Rect2(440.0, 760.0, 420.0, 80.0)


func _solo_mode_rect(mode_id: String) -> Rect2:
	if mode_id == "1v1":
		return Rect2(440.0, 596.0, 520.0, 76.0)
	return Rect2(440.0, 688.0, 520.0, 64.0)


func _pvp_p1_rect() -> Rect2:
	return Rect2(485.0, 620.0, 720.0, 96.0)


func _pvp_p2_rect() -> Rect2:
	return Rect2(485.0, 790.0, 720.0, 96.0)


func _pvp_keys_button_rect() -> Rect2:
	return Rect2(485.0, 984.0, 520.0, 68.0)


func _pvp_key_row_rect(player_index: int, action_index: int) -> Rect2:
	var arrow_x := 250.0 if player_index == 0 else 1270.0
	return Rect2(arrow_x - 30.0, 572.0 + float(action_index) * 70.0 - 16.0, 1020.0, 64.0)


func _pvp_key_reset_rect() -> Rect2:
	return Rect2(1380.0, 1160.0, 520.0, 70.0)


func _pvp_key_back_rect() -> Rect2:
	return Rect2(440.0, 1160.0, 300.0, 70.0)


func _pvp_key_arrow_x(player_index: int) -> float:
	return 250.0 if player_index == 0 else 1270.0


func _pvp_key_label_x(player_index: int) -> float:
	return 310.0 if player_index == 0 else 1330.0


func _pvp_key_box_x(player_index: int) -> float:
	return 850.0 if player_index == 0 else 1870.0


func _solo_aircraft_rect(side: int) -> Rect2:
	return Rect2(SOLO_RIGHT_X, 500.0 if side == 0 else 670.0, 900.0, 80.0)


func _solo_current_id(side: int) -> String:
	return GameConfig.selected_player_aircraft_id if side == 0 else GameConfig.selected_ai_aircraft_id


func _solo_current_official_flag(side: int) -> bool:
	return GameConfig.selected_player_aircraft_official if side == 0 else GameConfig.selected_ai_aircraft_official


func _solo_current_name(side: int) -> String:
	var id := _solo_current_id(side)
	var entry: Dictionary
	if _solo_current_official_flag(side):
		entry = GameConfig.get_official_aircraft(id)
	else:
		entry = GameConfig.get_aircraft(id)
		if entry.is_empty():
			entry = GameConfig.get_official_aircraft(id)
	var display := str(entry.get("display_name", "")).strip_edges()
	if not display.is_empty():
		return display
	return id if not id.is_empty() else "NONE"


## Which side of the Solo picker contains the current selection. A legacy
## default (no official flag yet) may still match the local official entry.
func _solo_effective_selection_list(side: int) -> int:
	var id := _solo_current_id(side)
	if _solo_current_official_flag(side) and not GameConfig.get_official_aircraft(id).is_empty():
		return 0
	return 0 if GameConfig.has_official_aircraft(id) else 1


func _picker_current_id() -> String:
	return _aircraft_picker_current_id


func _picker_current_official_flag() -> bool:
	return _aircraft_picker_current_official


func _picker_effective_selection_list() -> int:
	var id := _picker_current_id()
	if _picker_current_official_flag() and not GameConfig.get_official_aircraft(id).is_empty():
		return 0
	return 0 if GameConfig.has_official_aircraft(id) else 1


func _solo_pick_ids(list: int) -> Array:
	if list == 1 and not _aircraft_picker_allow_custom:
		return []
	if list == 0:
		return GameConfig.get_official_aircraft_ids()
	var ids: Array = []
	for raw_id in GameConfig.get_aircraft_ids():
		var id := str(raw_id)
		if not GameConfig.has_official_aircraft(id):
			ids.append(id)
	return ids


func _solo_pick_item_count(list: int) -> int:
	return _solo_pick_ids(list).size()


func _solo_pick_entry(list: int, index: int) -> Dictionary:
	var ids := _solo_pick_ids(list)
	if index < 0 or index >= ids.size():
		return {}
	var id := str(ids[index])
	return GameConfig.get_official_aircraft(id) if list == 0 else GameConfig.get_aircraft(id)


func _solo_pick_display_name(list: int, index: int) -> String:
	var ids := _solo_pick_ids(list)
	if index < 0 or index >= ids.size():
		return ""
	var entry := _solo_pick_entry(list, index)
	var display := str(entry.get("display_name", "")).strip_edges()
	return display if not display.is_empty() else str(ids[index])


func _solo_pick_view_rect(list: int) -> Rect2:
	return _aircrafts_view_rect(list)


func _solo_pick_max_scroll(list: int) -> float:
	var count := _solo_pick_item_count(list)
	if count <= 0:
		return 0.0
	var content_height := float(count) * AIRCRAFTS_ITEM_H + float(count - 1) * AIRCRAFTS_ITEM_GAP
	return maxf(0.0, content_height - AIRCRAFTS_VIEW_H)


func _solo_pick_item_rect(list: int, index: int) -> Rect2:
	var view := _solo_pick_view_rect(list)
	return Rect2(view.position.x, view.position.y + float(index) * AIRCRAFTS_ITEM_STRIDE - _solo_pick_scrolls[list], view.size.x, AIRCRAFTS_ITEM_H)


func _solo_pick_list_at(position: Vector2) -> int:
	for list in range(2):
		if _solo_pick_view_rect(list).has_point(position):
			return list
	return -1


func _solo_pick_index_at(list: int, position: Vector2) -> int:
	if not _solo_pick_view_rect(list).has_point(position):
		return -1
	for index in range(_solo_pick_item_count(list)):
		if _solo_pick_item_rect(list, index).has_point(position):
			return index
	return -1


func _solo_pick_ensure_visible(list: int, index: int) -> void:
	if index < 0 or index >= _solo_pick_item_count(list):
		return
	var top := float(index) * AIRCRAFTS_ITEM_STRIDE
	var bottom := top + AIRCRAFTS_ITEM_H
	var scroll: float = _solo_pick_scrolls[list]
	if top < scroll:
		scroll = top
	elif bottom > scroll + AIRCRAFTS_VIEW_H:
		scroll = bottom - AIRCRAFTS_VIEW_H
	_solo_pick_scrolls[list] = clampf(scroll, 0.0, _solo_pick_max_scroll(list))


func _open_solo_aircraft_picker(side: int, context: int = 0) -> void:
	## Compatibility entry point used by every existing selector. It only
	## prepares the request; the page itself is the generic picker below.
	side = clampi(side, 0, 1)
	var current_id := ""
	var current_official := true
	var allow_custom := true
	var target_label := ""
	var on_chosen: Callable
	var on_cancel: Callable
	match context:
		2:
			current_id = LanNetwork.get_local_aircraft_id()
			current_official = true
			allow_custom = false  # LAN protocol exchanges official aircraft ids only.
			target_label = "FOR LAN PLAYER AIRCRAFT  ·  OFFICIAL ONLY"
			on_chosen = Callable(self, "_picker_choose_lan")
			on_cancel = Callable(self, "_picker_cancel_lan")
		3:
			if side == 0:
				current_id = PvpConfig.p1_aircraft_id
				current_official = PvpConfig.p1_aircraft_official
				target_label = "FOR PVP PLAYER 1 AIRCRAFT"
			else:
				current_id = PvpConfig.p2_aircraft_id
				current_official = PvpConfig.p2_aircraft_official
				target_label = "FOR PVP PLAYER 2 AIRCRAFT"
			on_chosen = Callable(self, "_picker_choose_pvp").bind(side)
			on_cancel = Callable(self, "_picker_cancel_pvp")
		1:
			if side == 0:
				current_id = _debug_left_aircraft_id
				current_official = _debug_left_aircraft_official
				target_label = "FOR LEFT AI AIRCRAFT"
			else:
				current_id = _debug_right_aircraft_id
				current_official = _debug_right_aircraft_official
				target_label = "FOR RIGHT AI AIRCRAFT"
			on_chosen = Callable(self, "_picker_choose_debug").bind(side)
			on_cancel = Callable(self, "_picker_cancel_debug").bind(side)
		_:
			current_id = _solo_current_id(side)
			current_official = _solo_current_official_flag(side)
			target_label = "FOR PLAYER AIRCRAFT" if side == 0 else "FOR AI AIRCRAFT"
			on_chosen = Callable(self, "_picker_choose_solo").bind(side)
			on_cancel = Callable(self, "_picker_cancel_solo")
	_open_aircraft_picker(current_id, current_official, allow_custom, target_label, on_chosen, on_cancel)


func _open_aircraft_picker(current_id: String, current_official: bool, allow_custom: bool, target_label: String, on_chosen: Callable, on_cancel: Callable) -> void:
	## The one generic aircraft-selection page. Callers provide only:
	## current value/badge, optional custom-list availability, the caption and
	## callbacks. Title, hint, layout, list interaction and confirm keys are
	## identical for every entry point.
	_aircraft_picker_current_id = current_id
	_aircraft_picker_current_official = current_official
	_aircraft_picker_allow_custom = allow_custom
	_aircraft_picker_target_label = target_label
	_aircraft_picker_on_chosen = on_chosen
	_aircraft_picker_on_cancel = on_cancel
	_solo_pick_hover_list = -1
	_solo_pick_hover_index = -1
	_solo_pick_back_hover = false
	var wanted_id := _picker_current_id()
	var current_list := _picker_effective_selection_list()
	for list in range(2):
		var ids := _solo_pick_ids(list)
		var index := 0
		if list == current_list:
			var found := ids.find(wanted_id)
			if found >= 0:
				index = found
		_solo_pick_selected[list] = clampi(index, 0, maxi(ids.size() - 1, 0))
		_solo_pick_scrolls[list] = 0.0
		_solo_pick_ensure_visible(list, _solo_pick_selected[list])
	_solo_pick_focus_list = current_list
	if _solo_pick_item_count(_solo_pick_focus_list) <= 0:
		_solo_pick_focus_list = 1 - current_list
	_page = Page.SOLO_AIRCRAFT
	_sync_lan_edit_visibility()
	queue_redraw()


func _close_solo_aircraft_picker() -> void:
	_solo_pick_hover_list = -1
	_solo_pick_hover_index = -1
	_solo_pick_back_hover = false
	var cancel_callback := _aircraft_picker_on_cancel
	_aircraft_picker_on_chosen = Callable()
	_aircraft_picker_on_cancel = Callable()
	if cancel_callback.is_valid():
		cancel_callback.call()
	_sync_lan_edit_visibility()
	queue_redraw()


func _solo_pick_select_index(index: int) -> void:
	var list := _solo_pick_focus_list
	var count := _solo_pick_item_count(list)
	if count <= 0:
		return
	var new_index := clampi(index, 0, count - 1)
	if new_index == _solo_pick_selected[list]:
		return
	_solo_pick_selected[list] = new_index
	_solo_pick_ensure_visible(list, new_index)
	_solo_pick_hover_list = -1
	_solo_pick_hover_index = -1
	_play_menu_click()
	queue_redraw()


func _solo_pick_move(direction: int) -> void:
	_solo_pick_select_index(_solo_pick_selected[_solo_pick_focus_list] + direction)


func _solo_pick_switch_list(direction: int) -> void:
	var next := clampi(_solo_pick_focus_list + direction, 0, 1)
	if next == _solo_pick_focus_list or _solo_pick_item_count(next) <= 0:
		return
	_solo_pick_focus_list = next
	_solo_pick_ensure_visible(next, _solo_pick_selected[next])
	_solo_pick_hover_list = -1
	_solo_pick_hover_index = -1
	_play_menu_click()
	queue_redraw()


func _solo_pick_choose_selected() -> void:
	_choose_solo_aircraft(_solo_pick_focus_list, _solo_pick_selected[_solo_pick_focus_list])


func _choose_solo_aircraft(list: int, index: int) -> void:
	var ids := _solo_pick_ids(list)
	if index < 0 or index >= ids.size():
		return
	var id := str(ids[index])
	var on_chosen := _aircraft_picker_on_chosen
	if on_chosen.is_valid():
		on_chosen.call(id, list == 0)
	_play_menu_click()
	_aircraft_picker_on_chosen = Callable()
	_aircraft_picker_on_cancel = Callable()
	_solo_pick_hover_list = -1
	_solo_pick_hover_index = -1
	_sync_lan_edit_visibility()
	queue_redraw()


func _picker_choose_solo(id: String, official: bool, side: int) -> void:
	if side == 0:
		GameConfig.selected_player_aircraft_id = id
		GameConfig.selected_player_aircraft_official = official
	else:
		GameConfig.selected_ai_aircraft_id = id
		GameConfig.selected_ai_aircraft_official = official
	_page = Page.SOLO
	_solo_hover = ""


func _picker_cancel_solo() -> void:
	_page = Page.SOLO
	_solo_hover = ""


func _picker_choose_debug(id: String, official: bool, side: int) -> void:
	if side == 0:
		_debug_left_aircraft_id = id
		_debug_left_aircraft_official = official
	else:
		_debug_right_aircraft_id = id
		_debug_right_aircraft_official = official
	_page = Page.DEBUG
	_debug_focus = 2 if side == 0 else 4


func _picker_cancel_debug(side: int) -> void:
	_page = Page.DEBUG
	_debug_focus = 2 if side == 0 else 4


func _picker_choose_pvp(id: String, official: bool, side: int) -> void:
	if side == 0:
		PvpConfig.p1_aircraft_id = id
		PvpConfig.p1_aircraft_official = official
	else:
		PvpConfig.p2_aircraft_id = id
		PvpConfig.p2_aircraft_official = official
	_page = Page.PVP
	_pvp_hover = ""


func _picker_cancel_pvp() -> void:
	_page = Page.PVP
	_pvp_hover = ""


func _picker_choose_lan(id: String, _official: bool) -> void:
	LanNetwork.request_local_aircraft(id)
	_page = Page.LAN
	_lan_hover = ""
	_lan_status = ""


func _picker_cancel_lan() -> void:
	_page = Page.LAN
	_lan_hover = ""
	_lan_status = ""


func _gui_input_solo_aircraft(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hover_list := _solo_pick_list_at(event.position)
		var hover_index := _solo_pick_index_at(hover_list, event.position) if hover_list >= 0 else -1
		var back_hover := AIRCRAFTS_BACK_RECT.has_point(event.position)
		var changed := false
		if hover_list != _solo_pick_hover_list or hover_index != _solo_pick_hover_index:
			_solo_pick_hover_list = hover_list
			_solo_pick_hover_index = hover_index
			changed = true
		if hover_index >= 0 and _solo_pick_focus_list != hover_list:
			_solo_pick_focus_list = hover_list
			_solo_pick_ensure_visible(hover_list, _solo_pick_selected[hover_list])
			changed = true
		if back_hover != _solo_pick_back_hover:
			_solo_pick_back_hover = back_hover
			changed = true
		if changed:
			queue_redraw()
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if AIRCRAFTS_BACK_RECT.has_point(event.position):
				_play_menu_click()
				_close_solo_aircraft_picker()
				get_viewport().set_input_as_handled()
				return
			var list := _solo_pick_list_at(event.position)
			var index := _solo_pick_index_at(list, event.position) if list >= 0 else -1
			if list >= 0 and index >= 0:
				_solo_pick_focus_list = list
				_solo_pick_selected[list] = index
				_choose_solo_aircraft(list, index)
				get_viewport().set_input_as_handled()
			return
		var list := _solo_pick_list_at(event.position)
		if list >= 0 and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var direction := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			var rows := direction * 3.0 * maxf(float(event.factor), 1.0)
			_solo_pick_scrolls[list] = clampf(_solo_pick_scrolls[list] + rows * AIRCRAFTS_ITEM_STRIDE, 0.0, _solo_pick_max_scroll(list))
			_solo_pick_hover_list = -1
			_solo_pick_hover_index = -1
			queue_redraw()
			get_viewport().set_input_as_handled()


func _draw() -> void:
	# Clean black canvas; final art/background is intentionally not defined yet.
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK, true)
	_draw_dust_field()
	if _page == Page.CONFIG:
		_draw_config_page()
		return
	_draw_text(TITLE, TITLE_ORIGIN, TITLE_SCALE, Color(0.96, 0.96, 0.96, 1.0))
	var version_text := str(ProjectSettings.get_setting("application/config/version", "v0.1"))
	_draw_text(version_text, VERSION_ORIGIN, VERSION_SCALE, Color(0.62, 0.66, 0.72, 1.0))
	if GameSettings.debug_mode:
		_draw_text("DEBUG MODE ON", Vector2(VERSION_ORIGIN.x, VERSION_ORIGIN.y + 34.0), 3.0, Color(1.0, 0.72, 0.35, 1.0))
	if _page == Page.SOLO:
		_draw_solo_page()
	elif _page == Page.PVP:
		_draw_pvp_page()
	elif _page == Page.PVP_KEYS:
		_draw_pvp_keys_page()
	elif _page == Page.LAN:
		_draw_lan_page()
	elif _page == Page.SOLO_AIRCRAFT:
		_draw_solo_aircraft_page()
	elif _page == Page.SETTINGS:
		_draw_settings_page()
	elif _page == Page.KEYS:
		_draw_keybindings_page()
	elif _page == Page.DEBUG:
		_draw_debug_page()
	elif _page == Page.AIRCRAFTS:
		_draw_aircrafts_page()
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


func _draw_debug_page() -> void:
	if not GameSettings.debug_mode:
		return
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var dim := Color(0.60, 0.64, 0.70, 1.0)
	var heading_color := Color(0.64, 0.70, 0.78, 1.0)
	var disabled_arrow := Color(0.36, 0.38, 0.42, 1.0)
	# Left list positions have extra vertical room for the calibrated Fusion
	# sizes (pixel_scale 8 -> 64px font, cap height 48px; scale 4 -> 24px cap).
	_draw_text("DEBUG", Vector2(485.0, 410.0), 8.0, white)
	if _debug_focus == 0:
		_draw_text(">", Vector2(465.0, 470.0), 8.0, white)
	_draw_text("AI VS AI", Vector2(535.0, 470.0), 8.0, white if (_debug_focus == 0 or _debug_selected_mode == "ai_vs_ai") else light)
	_draw_text("AI CONTROLS BOTH SIDES", Vector2(535.0, 532.0), 4.0, dim)
	if _debug_focus == 8:
		_draw_text(">", Vector2(465.0, 586.0), 8.0, white)
	_draw_text("NEW CLASSIC", Vector2(535.0, 586.0), 8.0, white if (_debug_focus == 8 or _debug_selected_mode == "new_classic_1v1") else light)
	_draw_text("NEW RADAR + AI · 1V1 TEST", Vector2(535.0, 648.0), 4.0, dim)
	if _debug_focus == 1:
		_draw_text(">", Vector2(465.0, 702.0), 8.0, white)
	_draw_text("RADAR TEST", Vector2(535.0, 702.0), 8.0, white if (_debug_focus == 1 or _debug_selected_mode == "radar_test") else light)
	_draw_text("PLAYER · 3 TARGETS · Q/X LOCK", Vector2(535.0, 764.0), 4.0, dim)
	if _debug_focus == 7:
		_draw_text(">", Vector2(465.0, 870.0), 8.0, white)
	_draw_text("BACK", Vector2(535.0, 870.0), 8.0, white if _debug_focus == 7 else light)
	# Divider between the debug-mode list and the two-side options panel.
	draw_line(Vector2(1190.0, 430.0), Vector2(1190.0, 954.0), Color(0.24, 0.27, 0.31, 1.0), 2.0, false)
	var radar_mode := _debug_selected_mode == "radar_test"
	var new_classic_mode := _debug_selected_mode == "new_classic_1v1"
	for side in range(2):
		var col_x := _debug_col_x(side)
		var aircraft_focus := 2 if side == 0 else 4
		var difficulty_focus := 3 if side == 0 else 5
		var side_title := "LEFT AI" if side == 0 else "RIGHT AI"
		if radar_mode:
			side_title = "PLAYER" if side == 0 else "TARGETS x3"
		elif new_classic_mode:
			side_title = "PLAYER" if side == 0 else "ENEMY AI"
		_draw_text(side_title, Vector2(col_x, 470.0), 7.0, white)
		_draw_text("AIRCRAFT", Vector2(col_x, 545.0), 4.0, heading_color)
		var aircraft_rect := _debug_aircraft_rect(side)
		var aircraft_focused := _debug_focus == aircraft_focus
		if aircraft_focused:
			draw_rect(aircraft_rect, Color(0.10, 0.12, 0.15, 1.0), true)
		draw_rect(aircraft_rect, white if aircraft_focused else Color(0.45, 0.48, 0.54, 1.0), false, 3.0)
		var aircraft_name := _debug_aircraft_name(side)
		var aircraft_scale := 6.0
		var aircraft_max_width := aircraft_rect.size.x - 44.0 - 150.0
		while aircraft_scale > 3.0 and UiFont.text_width(aircraft_name, aircraft_scale) > aircraft_max_width:
			aircraft_scale -= 0.2
		UiFont.draw_top_left(self, aircraft_name, Vector2(aircraft_rect.position.x + 22.0, aircraft_rect.position.y + (aircraft_rect.size.y - UiFont.pixel_height(aircraft_scale)) * 0.5), aircraft_scale, white)
		var aircraft_hint := "SELECT"
		var aircraft_hint_scale := 2.5
		var aircraft_hint_x := aircraft_rect.end.x - 22.0 - UiFont.text_width(aircraft_hint, aircraft_hint_scale)
		UiFont.draw_top_left(self, aircraft_hint, Vector2(aircraft_hint_x, aircraft_rect.position.y + (aircraft_rect.size.y - UiFont.pixel_height(aircraft_hint_scale)) * 0.5), aircraft_hint_scale, light if aircraft_focused else dim)
		if not _debug_slot_disabled(difficulty_focus):
			_draw_text("DIFFICULTY", Vector2(col_x, 675.0), 4.0, heading_color)
			var difficulty_rect := _debug_difficulty_rect(side)
			var difficulty_focus_color := white if _debug_focus == difficulty_focus else light
			_draw_text("<", Vector2(col_x + 4.0, difficulty_rect.position.y + 20.0), 6.0, difficulty_focus_color)
			_draw_text(">", Vector2(col_x + 486.0, difficulty_rect.position.y + 20.0), 6.0, difficulty_focus_color)
			var difficulty_text := str(DIFFICULTIES[_debug_left_difficulty_index if side == 0 else _debug_right_difficulty_index])
			_draw_text(difficulty_text, Vector2(col_x + 68.0, difficulty_rect.position.y + 20.0), 6.0, white)
	# START button at the lower-right, same visual language as Solo's START.
	var start_rect := _solo_start_rect()
	if _debug_focus == 6:
		draw_rect(start_rect, Color(0.10, 0.12, 0.15, 1.0), true)
	draw_rect(start_rect, white if _debug_focus == 6 else Color(0.45, 0.48, 0.54, 1.0), false, 3.0)
	var start_width := UiFont.text_width("START", 8.0)
	_draw_text("START", start_rect.position + Vector2((start_rect.size.x - start_width) * 0.5, (start_rect.size.y - UiFont.pixel_height(8.0)) * 0.5), 8.0, white if _debug_focus == 6 else light)


func _draw_solo_pick_scrollbar(list: int, view: Rect2) -> void:
	var max_scroll := _solo_pick_max_scroll(list)
	if max_scroll <= 0.0:
		return
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var count := _solo_pick_item_count(list)
	var content_height := float(count) * AIRCRAFTS_ITEM_H + float(count - 1) * AIRCRAFTS_ITEM_GAP
	var track_x := view.end.x + 16.0
	draw_rect(Rect2(track_x, view.position.y, 8.0, view.size.y), Color(0.20, 0.22, 0.26, 1.0), true)
	var thumb_height := maxf(48.0, view.size.y * view.size.y / content_height)
	var t := clampf(float(_solo_pick_scrolls[list]) / max_scroll, 0.0, 1.0)
	draw_rect(Rect2(track_x, view.position.y + t * (view.size.y - thumb_height), 8.0, thumb_height), light, true)


func _draw_solo_pick_item(list: int, index: int, view: Rect2) -> void:
	var rect := _solo_pick_item_rect(list, index)
	var visible_rect := rect.intersection(view)
	if visible_rect.size.x <= 0.1 or visible_rect.size.y <= 0.1:
		return
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var selected := index == _solo_pick_selected[list]
	var focused := list == _solo_pick_focus_list
	var hovered := list == _solo_pick_hover_list and index == _solo_pick_hover_index
	var fill := Color(0.0, 0.0, 0.0, 1.0)
	if selected:
		fill = Color(0.10, 0.12, 0.15, 1.0) if focused else Color(0.06, 0.07, 0.09, 1.0)
	elif hovered:
		fill = Color(0.07, 0.08, 0.10, 1.0)
	draw_rect(visible_rect, fill, true)
	var border := Color(0.38, 0.41, 0.46, 1.0)
	if hovered or (focused and selected):
		border = white
	elif selected:
		border = Color(0.62, 0.66, 0.72, 1.0)
	elif focused:
		border = Color(0.56, 0.60, 0.67, 1.0)
	var border_width := 3.0 if hovered or (focused and selected) else 2.0
	_draw_aircrafts_item_border(rect, view, border, border_width)
	if rect.position.y >= view.position.y - 0.01 and rect.end.y <= view.end.y + 0.01:
		var ids := _solo_pick_ids(list)
		var id := str(ids[index]) if index >= 0 and index < ids.size() else ""
		var current := list == _picker_effective_selection_list() and id == _picker_current_id()
		var text := _solo_pick_display_name(list, index)
		var x := rect.position.x + AIRCRAFTS_NAME_PAD_X
		var reserve := 220.0 if current else 0.0
		var available_width := rect.size.x - AIRCRAFTS_NAME_PAD_X * 2.0 - reserve
		var pixel_scale := 8.0
		while pixel_scale > 3.0 and UiFont.text_width(text, pixel_scale) > available_width:
			pixel_scale -= 0.2
		var y := rect.position.y + (rect.size.y - UiFont.pixel_height(pixel_scale)) * 0.5
		UiFont.draw_top_left(self, text, Vector2(x, y), pixel_scale, white if selected or hovered else light)
		if current:
			var tag := "CURRENT"
			var tag_scale := 3.0
			var tag_x := rect.end.x - AIRCRAFTS_NAME_PAD_X - UiFont.text_width(tag, tag_scale)
			var tag_y := rect.position.y + (rect.size.y - UiFont.pixel_height(tag_scale)) * 0.5
			UiFont.draw_top_left(self, tag, Vector2(tag_x, tag_y), tag_scale, Color(0.72, 0.90, 0.78, 1.0))


func _draw_solo_aircraft_page() -> void:
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var dim := Color(0.50, 0.53, 0.58, 1.0)
	# One page for every aircraft-selection entry point. The title, hint,
	# two-column layout, selection highlight and confirm keys never vary.
	_draw_text(AIRCRAFT_PICKER_TITLE, Vector2(80.0, 312.0), 5.0, white)
	_draw_config_text_right(AIRCRAFT_PICKER_HINT, 2480.0, 330.0, 3.0, dim)
	_draw_text(_aircraft_picker_target_label, Vector2(80.0, 350.0), 3.0, light)
	draw_line(Vector2(1280.0, 390.0), Vector2(1280.0, 1240.0), Color(0.24, 0.27, 0.31, 1.0), 2.0, false)
	for list in range(2):
		var view := _solo_pick_view_rect(list)
		_draw_text("OFFICIAL AIRCRAFT" if list == 0 else "CUSTOM AIRCRAFT", Vector2(view.position.x, AIRCRAFTS_HEADER_Y), 6.0, white if list == _solo_pick_focus_list else light)
		var count := _solo_pick_item_count(list)
		if count == 0:
			_draw_text("NO ENTRIES", Vector2(view.position.x + AIRCRAFTS_NAME_PAD_X, view.position.y + 44.0), 4.0, dim)
		for index in range(count):
			var rect := _solo_pick_item_rect(list, index)
			if rect.end.y <= view.position.y:
				continue
			if rect.position.y >= view.end.y:
				break
			_draw_solo_pick_item(list, index, view)
		_draw_solo_pick_scrollbar(list, view)
	if _solo_pick_back_hover:
		_draw_text(">", Vector2(465.0, 1292.0), 7.0, white)
	_draw_text("BACK", Vector2(535.0, 1292.0), 7.0, white if _solo_pick_back_hover else light)


func _pvp_aircraft_name(id: String, official: bool) -> String:
	var entry: Dictionary = GameConfig.get_official_aircraft(id) if official else GameConfig.get_aircraft(id)
	if entry.is_empty():
		entry = GameConfig.get_aircraft(id) if official else GameConfig.get_official_aircraft(id)
	var display := str(entry.get("display_name", "")).strip_edges()
	return display if not display.is_empty() else (id if not id.is_empty() else "F-35A")


func _start_pvp() -> void:
	if _is_android_early_layout() or _pvp_start_pending:
		return
	PvpConfig.ensure_selections()
	_pvp_start_pending = true
	# Defer the scene change until the input callback has returned: changing
	# scenes frees this menu, and doing that synchronously from mouse/keyboard
	# input crashed exported builds with an access violation.
	call_deferred("_finish_pvp_start")


func _finish_pvp_start() -> void:
	# Keep the menu alive long enough for the short menu click to finish.
	await get_tree().create_timer(0.12).timeout
	get_tree().change_scene_to_file("res://scenes/pvp_main.tscn")


func _gui_input_pvp(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hover := ""
		if _pvp_p1_rect().has_point(event.position):
			hover = "p1"
		elif _pvp_p2_rect().has_point(event.position):
			hover = "p2"
		elif _pvp_keys_button_rect().has_point(event.position):
			hover = "keys"
		elif _solo_start_rect().has_point(event.position):
			hover = "start"
		elif _solo_back_rect().has_point(event.position):
			hover = "back"
		if hover != _pvp_hover:
			_pvp_hover = hover
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _pvp_p1_rect().has_point(event.position):
			_play_menu_click()
			_open_solo_aircraft_picker(0, 3)
			get_viewport().set_input_as_handled()
		elif _pvp_p2_rect().has_point(event.position):
			_play_menu_click()
			_open_solo_aircraft_picker(1, 3)
			get_viewport().set_input_as_handled()
		elif _pvp_keys_button_rect().has_point(event.position):
			_play_menu_click()
			_open_pvp_keys()
			get_viewport().set_input_as_handled()
		elif _solo_start_rect().has_point(event.position):
			_play_menu_click()
			_start_pvp()
			get_viewport().set_input_as_handled()
		elif _solo_back_rect().has_point(event.position):
			_play_menu_click()
			_enter_solo()
			get_viewport().set_input_as_handled()


func _draw_pvp_page() -> void:
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var dim := Color(0.45, 0.48, 0.54, 1.0)
	var heading := Color(0.64, 0.70, 0.78, 1.0)
	draw_line(Vector2(1280.0, 430.0), Vector2(1280.0, 1280.0), Color(0.24, 0.27, 0.31, 1.0), 2.0, false)
	_draw_text("CLASSIC PVP", Vector2(485.0, 420.0), 8.0, white)
	_draw_text("LOCAL TWO-PLAYER · SPLIT SCREEN · PC ONLY", Vector2(485.0, 510.0), 3.2, light)
	_draw_text("PLAYER 1 AIRCRAFT", Vector2(485.0, 590.0), 4.5, heading)
	_draw_lan_aircraft_card(_pvp_p1_rect(), _pvp_aircraft_name(PvpConfig.p1_aircraft_id, PvpConfig.p1_aircraft_official), true, _pvp_hover == "p1", white, light, dim)
	_draw_text("PLAYER 2 AIRCRAFT", Vector2(485.0, 760.0), 4.5, heading)
	_draw_lan_aircraft_card(_pvp_p2_rect(), _pvp_aircraft_name(PvpConfig.p2_aircraft_id, PvpConfig.p2_aircraft_official), true, _pvp_hover == "p2", white, light, dim)
	_draw_text("INDEPENDENT P1 / P2 KEYBINDINGS", Vector2(485.0, 950.0), 3.2, light)
	var keys_rect := _pvp_keys_button_rect()
	var keys_hovered := _pvp_hover == "keys"
	if keys_hovered:
		draw_rect(keys_rect, Color(0.10, 0.12, 0.15, 1.0), true)
	draw_rect(keys_rect, white if keys_hovered else Color(0.55, 0.59, 0.66, 1.0), false, 3.0)
	var keys_label := "PVP KEY BINDINGS"
	var keys_width := UiFont.text_width(keys_label, 4.0)
	UiFont.draw_top_left(self, keys_label, keys_rect.position + Vector2((keys_rect.size.x - keys_width) * 0.5, (keys_rect.size.y - UiFont.pixel_height(4.0)) * 0.5), 4.0, white)
	_draw_text("PLAYER 1", Vector2(1330.0, 520.0), 5.0, heading)
	_draw_text("W/S  THROTTLE", Vector2(1360.0, 590.0), 4.0, white)
	_draw_text("A/D  STEER", Vector2(1360.0, 650.0), 4.0, white)
	_draw_text("SPACE  FIRE", Vector2(1360.0, 710.0), 4.0, white)
	_draw_text("F  SWITCH   E  CHAFF   R  RELOAD", Vector2(1360.0, 770.0), 3.4, light)
	_draw_text("PLAYER 2", Vector2(1330.0, 880.0), 5.0, heading)
	_draw_text("I/K  THROTTLE", Vector2(1360.0, 950.0), 4.0, white)
	_draw_text("J/L  STEER", Vector2(1360.0, 1010.0), 4.0, white)
	_draw_text("U  FIRE", Vector2(1360.0, 1070.0), 4.0, white)
	_draw_text("O  SWITCH   P  CHAFF   H  RELOAD", Vector2(1360.0, 1130.0), 3.4, light)
	_draw_text("GLOBAL PAUSE: ESC OR LEFT-HALF PAUSE BUTTON", Vector2(485.0, 1200.0), 3.0, dim)
	var start_rect := _solo_start_rect()
	var start_hovered := _pvp_hover == "start"
	if start_hovered:
		draw_rect(start_rect, Color(0.10, 0.12, 0.15, 1.0), true)
	draw_rect(start_rect, white, false, 3.0)
	var start_width := UiFont.text_width("START", 8.0)
	UiFont.draw_top_left(self, "START", start_rect.position + Vector2((start_rect.size.x - start_width) * 0.5, (start_rect.size.y - UiFont.pixel_height(8.0)) * 0.5), 8.0, white)
	_draw_lan_back_label("BACK", _pvp_hover == "back", white, light)


func _open_pvp_keys() -> void:
	PvpConfig.load_bindings()
	_page = Page.PVP_KEYS
	_pvp_key_waiting_action = ""
	_pvp_key_waiting_player = -1
	_pvp_key_hover_player = -1
	_pvp_key_hover_action = ""
	_pvp_key_hover_reset = false
	_pvp_key_hover_back = false
	_pvp_key_error = ""
	queue_redraw()


func _return_to_pvp_setup() -> void:
	_page = Page.PVP
	_pvp_hover = ""
	_pvp_key_waiting_action = ""
	_pvp_key_waiting_player = -1
	_pvp_key_error = ""
	_pvp_key_hover_player = -1
	_pvp_key_hover_action = ""
	queue_redraw()


func _pvp_key_hit(position: Vector2) -> Array:
	for player_index in range(2):
		for action_index in range(PvpConfig.ACTIONS.size()):
			if _pvp_key_row_rect(player_index, action_index).has_point(position):
				return [player_index, str(PvpConfig.ACTIONS[action_index])]
	return []


func _gui_input_pvp_keys(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hit := _pvp_key_hit(event.position)
		var hover_player: int = int(hit[0]) if not hit.is_empty() else -1
		var hover_action: String = str(hit[1]) if not hit.is_empty() else ""
		var hover_reset := _pvp_key_reset_rect().has_point(event.position)
		var hover_back := _pvp_key_back_rect().has_point(event.position)
		if hover_player != _pvp_key_hover_player or hover_action != _pvp_key_hover_action or hover_reset != _pvp_key_hover_reset or hover_back != _pvp_key_hover_back:
			_pvp_key_hover_player = hover_player
			_pvp_key_hover_action = hover_action
			_pvp_key_hover_reset = hover_reset
			_pvp_key_hover_back = hover_back
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _pvp_key_reset_rect().has_point(event.position):
			_play_menu_click()
			PvpConfig.reset_defaults()
			_pvp_key_waiting_action = ""
			_pvp_key_waiting_player = -1
			_pvp_key_error = ""
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if _pvp_key_back_rect().has_point(event.position):
			_play_menu_click()
			_return_to_pvp_setup()
			get_viewport().set_input_as_handled()
			return
		var hit := _pvp_key_hit(event.position)
		if not hit.is_empty():
			_play_menu_click()
			_pvp_key_waiting_player = int(hit[0])
			_pvp_key_waiting_action = str(hit[1])
			_pvp_key_error = ""
			queue_redraw()
			get_viewport().set_input_as_handled()


func _draw_pvp_keys_page() -> void:
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var heading := Color(0.64, 0.70, 0.78, 1.0)
	_draw_text("KEY BINDINGS", Vector2(485.0, 430.0), 8.0, white)
	for player_index in range(2):
		_draw_text("PLAYER %d" % (player_index + 1), Vector2(_pvp_key_label_x(player_index), 500.0), 5.0, heading)
		var keys := PvpConfig.bindings_for(player_index)
		for action_index in range(PvpConfig.ACTIONS.size()):
			var action := str(PvpConfig.ACTIONS[action_index])
			var y := 572.0 + float(action_index) * 70.0
			var waiting := _pvp_key_waiting_player == player_index and _pvp_key_waiting_action == action
			var hovered := _pvp_key_hover_player == player_index and _pvp_key_hover_action == action
			var focused := waiting or hovered
			if focused:
				_draw_text(">", Vector2(_pvp_key_arrow_x(player_index), y), 6.0, white)
			var label := str(PvpConfig.ACTION_LABELS.get(action, action))
			_draw_text(label, Vector2(_pvp_key_label_x(player_index), y), 5.0, white if focused else light)
			var key_rect := Rect2(_pvp_key_box_x(player_index), y - 16.0, 370.0, 64.0)
			draw_rect(key_rect, Color.BLACK, true)
			if focused:
				draw_rect(key_rect, Color(0.10, 0.12, 0.15, 1.0), true)
			draw_rect(key_rect, white if focused else Color(0.42, 0.45, 0.50, 1.0), false, 2.0)
			var key_text := OS.get_keycode_string(int(keys.get(action, 0)))
			var key_color := white if focused else light
			if waiting and not _pvp_key_error.is_empty():
				key_text = "RESERVED" if _pvp_key_error.contains("RESERVED") else "IN USE"
				key_color = Color(1.0, 0.48, 0.48, 1.0)
			elif waiting:
				key_text = "PRESS A KEY"
			_draw_text(key_text, Vector2(key_rect.position.x + 28.0, y), 4.5 if waiting else 5.0, key_color)
	if _pvp_key_hover_reset:
		_draw_text(">", Vector2(1380.0, 1190.0), 6.0, white)
	_draw_text("RESET DEFAULTS", Vector2(1420.0, 1190.0), 5.0, white if _pvp_key_hover_reset else light)
	if _pvp_key_hover_back:
		_draw_text(">", Vector2(430.0, 1190.0), 7.0, white)
	_draw_text("BACK", Vector2(485.0, 1190.0), 7.0, white if _pvp_key_hover_back else light)


func _draw_solo_page() -> void:
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var dim := Color(0.42, 0.42, 0.42, 1.0)
	var heading_color := Color(0.64, 0.70, 0.78, 1.0)
	# Subtle divider between mode list and the selected-mode settings.
	draw_line(Vector2(1190.0, 430.0), Vector2(1190.0, 1280.0), Color(0.24, 0.27, 0.31, 1.0), 2.0, false)
	# ----- Left: solo mode hierarchy -----
	_draw_text("CLASSIC", Vector2(SOLO_LEFT_X, 500.0), 7.0, light)
	for mode_entry in [["1v1", "1V1", 620.0], ["5v5", "5v5", 700.0]]:
		var mode_id := str(mode_entry[0])
		var mode_y := float(mode_entry[2])
		var mode_selected := _solo_mode == mode_id
		if mode_selected:
			_draw_text(">", Vector2(SOLO_ARROW_X, mode_y), 8.0, white)
		var mode_color := white if mode_selected else light
		if _solo_hover == "mode_" + mode_id:
			mode_color = white
		_draw_text(str(mode_entry[1]), Vector2(SOLO_SUB_X, mode_y), 8.0, mode_color)
	if _is_android_early_layout():
		_draw_text("PVP", Vector2(SOLO_SUB_X, 790.0), 8.0, dim)
	else:
		_draw_text("PVP", Vector2(SOLO_SUB_X, 790.0), 8.0, white if _solo_hover == "pvp" else light)
	_draw_text("CREATIVE", Vector2(SOLO_LEFT_X, 910.0), 8.0, dim)
	_draw_text("BACK", Vector2(SOLO_LEFT_X, 1135.0), 7.0, white if _solo_hover == "back" else light)
	if _solo_mode == "1v1":
		_draw_solo_right_1v1(white, light, dim)
	else:
		_draw_solo_right_5v5(white, light, dim, heading_color)
	# START button in the lower-right.
	var start_rect := _solo_start_rect()
	var start_hovered := _solo_hover == "start"
	if start_hovered:
		draw_rect(start_rect, Color(0.10, 0.12, 0.15, 1.0), true)
	draw_rect(start_rect, white, false, 3.0)
	var start_width := UiFont.text_width("START", 8.0)
	_draw_text("START", start_rect.position + Vector2((start_rect.size.x - start_width) * 0.5, (start_rect.size.y - UiFont.pixel_height(8.0)) * 0.5), 8.0, white)


func _draw_solo_aircraft_card(side: int, white: Color, light: Color, dim: Color) -> void:
	var heading_color := Color(0.64, 0.70, 0.78, 1.0)
	_draw_text("PLAYER AIRCRAFT" if side == 0 else "AI AIRCRAFT", Vector2(SOLO_RIGHT_X, 462.0 if side == 0 else 635.0), 5.0, heading_color)
	var box := _solo_aircraft_rect(side)
	var hovered := _solo_hover == "aircraft_%d" % side
	if hovered:
		draw_rect(box, Color(0.10, 0.12, 0.15, 1.0), true)
	draw_rect(box, white if hovered else Color(0.45, 0.48, 0.54, 1.0), false, 3.0)
	var name_text := _solo_current_name(side)
	var name_scale := 7.0
	var max_name_width := box.size.x - 72.0 - 190.0
	while name_scale > 3.5 and UiFont.text_width(name_text, name_scale) > max_name_width:
		name_scale -= 0.2
	_draw_text(name_text, Vector2(box.position.x + 36.0, box.position.y + (box.size.y - UiFont.pixel_height(name_scale)) * 0.5), name_scale, white)
	var hint := "SELECT"
	var hint_scale := 3.0
	var hint_x := box.end.x - 28.0 - UiFont.text_width(hint, hint_scale)
	UiFont.draw_top_left(self, hint, Vector2(hint_x, box.position.y + (box.size.y - UiFont.pixel_height(hint_scale)) * 0.5), hint_scale, light if hovered else dim)


func _draw_solo_right_1v1(white: Color, light: Color, dim: Color) -> void:
	for side in range(2):
		_draw_solo_aircraft_card(side, white, light, dim)
	var heading_color := Color(0.64, 0.70, 0.78, 1.0)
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


func _draw_solo_right_5v5(white: Color, light: Color, dim: Color, heading_color: Color) -> void:
	_draw_solo_aircraft_card(0, white, light, dim)
	_draw_text("AI TEAM", Vector2(SOLO_RIGHT_X, 635.0), 5.0, heading_color)
	_draw_text("9 RANDOM OFFICIAL AIRCRAFT", Vector2(SOLO_RIGHT_X, 690.0), 5.0, white)
	_draw_text("4 BLUE WINGMEN + 5 RED AIRCRAFT", Vector2(SOLO_RIGHT_X, 755.0), 4.0, light)
	_draw_text("AI DIFFICULTY", Vector2(SOLO_RIGHT_X, 812.0), 5.0, heading_color)
	_draw_text("RANDOM MIX", Vector2(SOLO_RIGHT_X, 875.0), 6.0, white)
	_draw_text("FULLSIM 50%   EXPOWER 50%", Vector2(SOLO_RIGHT_X, 950.0), 3.5, light)
	_draw_text("ROSTER AND DIFFICULTIES ARE RE-ROLLED EVERY MATCH", Vector2(SOLO_RIGHT_X, 1010.0), 3.0, dim)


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
	var switch_text_width := UiFont.text_width(switch_text, 6.0)
	_draw_text(switch_text, knob_rect.position + Vector2((knob_rect.size.x - switch_text_width) * 0.5, (knob_rect.size.y - UiFont.pixel_height(6.0)) * 0.5), 6.0, Color.BLACK if GameSettings.touch_mode else white)
	# --- Key bindings entry ---
	if _settings_focus == 3:
		_draw_text(">", Vector2(SETTINGS_ARROW_X, 1045.0), 7.0, focus_color)
	_draw_text("KEY BINDINGS", Vector2(SETTINGS_LABEL_X, 1045.0), 7.0, white if _settings_focus == 3 else light)
	# --- Language ---
	if _settings_focus == 4:
		_draw_text(">", Vector2(SETTINGS_ARROW_X, 1150.0), 7.0, focus_color)
	_draw_text("LANGUAGE", Vector2(SETTINGS_LABEL_X, 1150.0), 7.0, white if _settings_focus == 4 else light)
	draw_rect(SETTINGS_LANGUAGE_BUTTON, Color.BLACK, true)
	if _settings_focus == 4:
		draw_rect(SETTINGS_LANGUAGE_BUTTON, Color(0.10, 0.12, 0.15, 1.0), true)
	draw_rect(SETTINGS_LANGUAGE_BUTTON, white if _settings_focus == 4 else Color(0.45, 0.48, 0.54, 1.0), false, 3.0)
	var language_text := "简体中文" if Loc.get_language() == "zh_CN" else "English"
	_draw_text(language_text, SETTINGS_LANGUAGE_BUTTON.position + Vector2(30.0, (SETTINGS_LANGUAGE_BUTTON.size.y - 35.0) * 0.5), 7.0, white)
	# --- Back ---
	if _settings_focus == 5:
		_draw_text(">", Vector2(SETTINGS_ARROW_X, 1310.0), 7.0, focus_color)
	_draw_text("BACK", Vector2(SETTINGS_LABEL_X, 1310.0), 7.0, white if _settings_focus == 5 else light)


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
	if _keys_focus == GameSettings.ACTIONS.size():
		_draw_text(">", Vector2(KEYS_ARROW_X, 1190.0), 7.0, white)
	_draw_text("BACK", Vector2(485.0, 1190.0), 7.0, white if _keys_focus == GameSettings.ACTIONS.size() else light)


func _draw_aircrafts_name(list: int, index: int, rect: Rect2, color: Color) -> void:
	var text := _aircrafts_display_name(list, index)
	if text.is_empty():
		return
	var x := rect.position.x + AIRCRAFTS_NAME_PAD_X
	var right_reserve := 0.0
	if list == _aircrafts_focus_list and index == _aircrafts_selected[list]:
		right_reserve = AIRCRAFTS_ACTION_INSET_X + AIRCRAFTS_ACTION_NAME_GAP + AIRCRAFTS_ACTION_W
		if not _aircrafts_show_official:
			right_reserve += AIRCRAFTS_ACTION_W + AIRCRAFTS_ACTION_GAP
	var available_width := rect.size.x - AIRCRAFTS_NAME_PAD_X * 2.0 - right_reserve
	# Fusion A+B: 8px Latin is primary, 10px Chinese switches in via fallback.
	# Start at the approved menu/list size 40 (pixel_scale 8); shrink in small
	# steps if a future configured name is too long for the remaining space.
	var pixel_scale := 8.0
	while pixel_scale > 3.0 and UiFont.text_width(text, pixel_scale) > available_width:
		pixel_scale -= 0.2
	var glyph_height := UiFont.pixel_height(pixel_scale)
	var y := rect.position.y + (rect.size.y - glyph_height) * 0.5
	UiFont.draw_top_left(self, text, Vector2(x, y), pixel_scale, color)


func _draw_aircrafts_item_border(rect: Rect2, view: Rect2, color: Color, width: float) -> void:
	var x0 := rect.position.x
	var x1 := rect.end.x
	var y0 := rect.position.y
	var y1 := rect.end.y
	var visible_top := maxf(y0, view.position.y)
	var visible_bottom := minf(y1, view.end.y)
	if visible_bottom <= visible_top:
		return
	draw_line(Vector2(x0, visible_top), Vector2(x0, visible_bottom), color, width, false)
	draw_line(Vector2(x1, visible_top), Vector2(x1, visible_bottom), color, width, false)
	if y0 >= view.position.y - 0.01 and y0 <= view.end.y + 0.01:
		draw_line(Vector2(x0, y0), Vector2(x1, y0), color, width, false)
	if y1 >= view.position.y - 0.01 and y1 <= view.end.y + 0.01:
		draw_line(Vector2(x0, y1), Vector2(x1, y1), color, width, false)


func _draw_aircrafts_small_button(rect: Rect2, label: String, hovered: bool, danger: bool = false) -> void:
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var border := Color(0.45, 0.48, 0.54, 1.0)
	var text_color := Color(0.72, 0.75, 0.80, 1.0)
	if hovered:
		draw_rect(rect, Color(0.10, 0.12, 0.15, 1.0), true)
		border = white
		text_color = white
	if danger:
		text_color = GamePalette.BRIGHT_RED if hovered else Color(0.90, 0.55, 0.55, 1.0)
	draw_rect(rect, border, false, 2.0)
	UiFont.draw_centered(self, label, rect.position + rect.size * 0.5, 2.6, text_color)


func _draw_aircrafts_actions(list: int, index: int) -> void:
	var rects := _aircrafts_action_rects(list, index)
	if rects.is_empty():
		return
	var ids: Array = _aircrafts_ids(list)
	var item_id := str(ids[index]) if index >= 0 and index < ids.size() else ""
	var pending_delete := _aircrafts_pending_delete_list == list and _aircrafts_pending_delete_id == item_id
	for action in ["delete", "copy"]:
		if not rects.has(action):
			continue
		var label := "COPY"
		if action == "delete":
			label = "CONFIRM" if pending_delete else "DELETE"
		var hovered: bool = _aircrafts_action_hover == action and _aircrafts_action_hover_list == list and _aircrafts_action_hover_index == index
		_draw_aircrafts_small_button(rects[action], label, hovered, action == "delete")


func _draw_aircrafts_item(list: int, index: int, view: Rect2) -> void:
	var rect := _aircrafts_item_rect(list, index)
	var visible_rect := rect.intersection(view)
	if visible_rect.size.x <= 0.1 or visible_rect.size.y <= 0.1:
		return
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var focused := list == _aircrafts_focus_list
	var selected := index == _aircrafts_selected[list]
	var fill := Color(0.0, 0.0, 0.0, 1.0)
	if selected:
		fill = Color(0.10, 0.12, 0.15, 1.0) if focused else Color(0.06, 0.07, 0.09, 1.0)
	draw_rect(visible_rect, fill, true)
	var border := Color(0.38, 0.41, 0.46, 1.0)
	if focused and selected:
		border = white
	elif selected:
		border = Color(0.62, 0.66, 0.72, 1.0)
	elif focused:
		border = Color(0.56, 0.60, 0.67, 1.0)
	var border_width := 3.0 if focused and selected else 2.0
	_draw_aircrafts_item_border(rect, view, border, border_width)
	# Text is drawn only once its row is fully inside the viewport; partially
	# scrolled rows keep their clipped frame/fill without spilling glyphs out.
	if rect.position.y >= view.position.y - 0.01 and rect.end.y <= view.end.y + 0.01:
		_draw_aircrafts_name(list, index, rect, white if selected else light)
		_draw_aircrafts_actions(list, index)


func _draw_aircrafts_scrollbar(list: int, view: Rect2) -> void:
	var max_scroll := _aircrafts_max_scroll(list)
	if max_scroll <= 0.0:
		return
	var count := _aircrafts_item_count(list)
	var content_height := float(count) * AIRCRAFTS_ITEM_H + float(count - 1) * AIRCRAFTS_ITEM_GAP
	var track_x := view.end.x + 14.0
	draw_rect(Rect2(track_x, view.position.y, 8.0, view.size.y), Color(0.20, 0.22, 0.26, 1.0), true)
	var thumb_height := maxf(48.0, view.size.y * view.size.y / content_height)
	var scroll_t := clampf(_aircrafts_scrolls[list] / max_scroll, 0.0, 1.0)
	var thumb_y := view.position.y + scroll_t * (view.size.y - thumb_height)
	var color := Color(0.94, 0.94, 0.94, 1.0) if list == _aircrafts_focus_list else Color(0.72, 0.75, 0.80, 1.0)
	draw_rect(Rect2(track_x, thumb_y, 8.0, thumb_height), color, true)


func _draw_aircrafts_page() -> void:
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var dim := Color(0.50, 0.53, 0.58, 1.0)
	draw_line(Vector2(1280.0, 390.0), Vector2(1280.0, 1240.0), Color(0.24, 0.27, 0.31, 1.0), 2.0, false)
	for list in range(2):
		var view := _aircrafts_view_rect(list)
		_draw_text("AIRCRAFTS" if list == 0 else "MISSILES", Vector2(view.position.x, AIRCRAFTS_HEADER_Y), 8.0, white if list == _aircrafts_focus_list else light)
		var count := _aircrafts_item_count(list)
		if count == 0:
			_draw_text("NO ENTRIES", Vector2(view.position.x + AIRCRAFTS_NAME_PAD_X, view.position.y + 44.0), 4.0, dim)
		for index in range(count):
			var rect := _aircrafts_item_rect(list, index)
			if rect.end.y <= view.position.y:
				continue
			if rect.position.y >= view.end.y:
				break
			_draw_aircrafts_item(list, index, view)
		_draw_aircrafts_scrollbar(list, view)
	if _aircrafts_back_hover:
		_draw_text(">", Vector2(465.0, 1292.0), 7.0, white)
	_draw_text("BACK", Vector2(535.0, 1292.0), 7.0, white if _aircrafts_back_hover else light)
	var page_name := "OFFICIAL" if _aircrafts_show_official else "CUSTOM"
	var page_color := Color(0.72, 0.90, 0.78, 1.0) if _aircrafts_show_official else Color(1.0, 0.77, 0.42, 1.0)
	_draw_text(Loc.t("PAGE  /  %s", [Loc.t(page_name)]), Vector2(1060.0, 1316.0 - UiFont.pixel_height(4.0) * 0.5), 4.0, page_color)
	var switch_label := "< SHOW CUSTOM" if _aircrafts_show_official else "SHOW OFFICIAL >"
	_draw_config_button(AIRCRAFTS_SWITCH_RECT, switch_label, _aircrafts_switch_hover, light)


func _draw_config_text_right(text: String, right_x: float, y: float, pixel_scale: float, color: Color) -> void:
	UiFont.draw_top_left(self, text, Vector2(right_x - UiFont.text_width(text, pixel_scale), y), pixel_scale, color)


func _draw_config_button(rect: Rect2, label: String, hovered: bool, normal_color: Color) -> void:
	var white := Color(0.94, 0.94, 0.94, 1.0)
	if hovered:
		draw_rect(rect, Color(0.10, 0.12, 0.15, 1.0), true)
	draw_rect(rect, white if hovered else Color(0.45, 0.48, 0.54, 1.0), false, 3.0)
	UiFont.draw_centered(self, label, rect.position + rect.size * 0.5, 4.0, white if hovered else normal_color)


func _draw_config_row(index: int, view: Rect2) -> void:
	var row := _config_row_rect(index)
	if row.position.y < view.position.y - 0.01 or row.end.y > view.end.y + 0.01:
		# During a drag rows can be partially visible; only paint the selected
		# highlight until the row is fully in view (release snaps to row edges).
		if index == _config_selected_index:
			var clipped := row.intersection(view)
			if clipped.size.y > 0.1:
				draw_rect(clipped, Color(0.06, 0.07, 0.09, 1.0), true)
		return
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var heading_color := Color(0.64, 0.70, 0.78, 1.0)
	var entry: Dictionary = _config_entries[index]
	var selected := index == _config_selected_index
	var official := _config_official
	if selected:
		draw_rect(row, Color(0.06, 0.07, 0.09, 1.0), true)
	draw_line(Vector2(CONFIG_VIEW_X, row.end.y - 1.0), Vector2(CONFIG_VIEW_X + CONFIG_VIEW_W, row.end.y - 1.0), Color(0.14, 0.16, 0.19, 1.0), 1.0, false)
	UiFont.draw_top_left(self, str(entry.get("path", "")), Vector2(CONFIG_TEXT_X, row.position.y + 8.0), 3.5, white if selected else light)
	UiFont.draw_top_left(self, str(entry.get("desc", "")), Vector2(CONFIG_TEXT_X, row.position.y + 43.0), 3.0, heading_color)
	if index == _config_editing_index:
		return
	var box := _config_value_box_rect(index)
	draw_rect(box, Color(0.02, 0.03, 0.04, 1.0), true)
	var error_text := str(entry.get("error", ""))
	var kind := str(entry.get("kind", "float"))
	var border := Color(0.45, 0.48, 0.54, 1.0)
	var border_width := 2.0
	if official:
		border = Color(0.32, 0.35, 0.40, 1.0)
	elif not error_text.is_empty():
		border = GamePalette.BRIGHT_RED
		border_width = 3.0
	elif selected:
		border = white
		border_width = 3.0
	elif kind == "readonly":
		border = Color(0.32, 0.35, 0.40, 1.0)
	draw_rect(box, border, false, border_width)
	if kind == "readonly":
		# A tiny diagonal hatch marks the read-only id box.
		draw_line(box.position + Vector2(8.0, box.size.y - 8.0), box.position + Vector2(24.0, 8.0), Color(0.32, 0.35, 0.40, 1.0), 2.0, false)
	var value_text := str(entry.get("text", ""))
	var value_scale := 3.5
	var max_value_width := box.size.x - 40.0
	while value_scale > 2.2 and UiFont.text_width(value_text, value_scale) > max_value_width:
		value_scale -= 0.1
	var value_color := white if selected and kind != "readonly" and not official else light
	if kind == "readonly" or official:
		value_color = Color(0.58, 0.62, 0.68, 1.0)
	if not error_text.is_empty():
		value_color = Color(1.0, 0.72, 0.72, 1.0)
	var value_y := box.position.y + (box.size.y - UiFont.pixel_height(value_scale)) * 0.5
	var value_x := box.end.x - 18.0 - UiFont.text_width(value_text, value_scale)
	UiFont.draw_top_left(self, value_text, Vector2(value_x, value_y), value_scale, value_color)


func _draw_config_page() -> void:
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var dim := Color(0.55, 0.60, 0.66, 1.0)
	_draw_text(Loc.t("CONFIG-%s", [_config_display_name()]), CONFIG_TITLE_ORIGIN, 6.0, white)
	_draw_text(_config_subtitle(), CONFIG_SUBTITLE_ORIGIN, 3.0, Color(0.64, 0.70, 0.78, 1.0))
	_draw_text("PARAMETER  /  DESCRIPTION", Vector2(CONFIG_TEXT_X, 188.0), 2.8, dim)
	_draw_config_text_right("VALUE", CONFIG_VALUE_X + CONFIG_VALUE_W, 188.0, 2.8, dim)
	var view := _config_view_rect()
	for index in range(_config_entries.size()):
		var row := _config_row_rect(index)
		if row.end.y <= view.position.y + 0.01:
			continue
		if row.position.y >= view.end.y - 0.01:
			break
		_draw_config_row(index, view)
	var max_scroll := _config_max_scroll()
	if max_scroll > 0.0:
		var count := _config_entries.size()
		var content_height := float(count) * CONFIG_ROW_H
		var track_x := CONFIG_VIEW_X + CONFIG_VIEW_W + 16.0
		draw_rect(Rect2(track_x, CONFIG_VIEW_TOP, 8.0, CONFIG_VIEW_H), Color(0.20, 0.22, 0.26, 1.0), true)
		var thumb_height := maxf(48.0, CONFIG_VIEW_H * CONFIG_VIEW_H / content_height)
		var scroll_t := clampf(_config_scroll / max_scroll, 0.0, 1.0)
		draw_rect(Rect2(track_x, CONFIG_VIEW_TOP + scroll_t * (CONFIG_VIEW_H - thumb_height), 8.0, thumb_height), light, true)
	_draw_config_button(CONFIG_BACK_RECT, "BACK", _config_back_hover, light)
	var action_label := "COPY AS CUSTOM" if _config_official else "APPLY"
	var action_color := white if (_config_official or ConfigEditor.has_changes(_config_entries)) else light
	_draw_config_button(CONFIG_APPLY_RECT, action_label, _config_apply_hover, action_color)
	var status := _config_status_text
	var status_color := GamePalette.BRIGHT_RED if _config_status_error else Color(0.72, 0.90, 0.78, 1.0)
	if status.is_empty() and _config_editing_index >= 0:
		status = "EDITING - ENTER TO CONFIRM"
		status_color = Color(1.0, 0.77, 0.42, 1.0)
	elif status.is_empty() and ConfigEditor.has_changes(_config_entries):
		status = "UNSAVED CHANGES - CLICK APPLY"
		status_color = Color(1.0, 0.77, 0.42, 1.0)
	elif status.is_empty() and _config_official:
		status = "OFFICIAL PRESET - READ ONLY"
		status_color = Color(0.72, 0.90, 0.78, 1.0)
	if not status.is_empty():
		var status_x := CONFIG_BACK_RECT.end.x + 40.0
		var available_width := CONFIG_APPLY_RECT.position.x - 40.0 - status_x
		var status_scale := 3.0
		while status_scale > 2.0 and UiFont.text_width(status, status_scale) > available_width:
			status_scale -= 0.1
		UiFont.draw_top_left(self, status, Vector2(status_x, 1307.0), status_scale, status_color)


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
	UiFont.draw_top_left(self, text, origin, pixel_scale, color)


# ============================================================================
# LAN page: direct-IP host/join setup, lobby, official aircraft selection/ready
# ============================================================================

func _enter_lan_page() -> void:
	_page = Page.LAN
	_lan_hover = ""
	_lan_status = ""
	_lan_ipv4_cache = LanNetwork.get_local_ipv4_addresses()
	_sync_lan_edit_visibility()
	queue_redraw()


func _lan_escape() -> void:
	if LanNetwork.phase != LanNetwork.Phase.IDLE:
		_lan_leave_session()
	else:
		_lan_status = ""
		_return_to_main()


func _lan_leave_session() -> void:
	LanNetwork.leave()
	_lan_status = ""
	_lan_hover = ""
	_sync_lan_edit_visibility()
	queue_redraw()


func _lan_parse_port() -> int:
	var raw := _lan_port_edit.text.strip_edges() if _lan_port_edit != null else ""
	if raw.is_empty():
		return LanNetwork.DEFAULT_PORT
	if not raw.is_valid_int():
		return -1
	var port_value := int(raw)
	if port_value < 1 or port_value > 65535:
		return -1
	return port_value


func _lan_handle_host() -> void:
	var port_value := _lan_parse_port()
	if port_value < 0:
		_lan_status = "ENTER A PORT BETWEEN 1 AND 65535"
		queue_redraw()
		return
	_lan_status = ""
	LanNetwork.set_local_name(_lan_name_edit.text if _lan_name_edit != null else "")
	var err := LanNetwork.host_game(port_value)
	if err != OK and LanNetwork.last_error.is_empty():
		_lan_status = "CANNOT START HOST"
	_sync_lan_edit_visibility()
	queue_redraw()


func _lan_handle_join() -> void:
	var address := _lan_ip_edit.text.strip_edges() if _lan_ip_edit != null else ""
	if address.is_empty():
		_lan_status = "ENTER THE HOST IP"
		queue_redraw()
		return
	var port_value := _lan_parse_port()
	if port_value < 0:
		_lan_status = "ENTER A PORT BETWEEN 1 AND 65535"
		queue_redraw()
		return
	_lan_status = ""
	LanNetwork.set_local_name(_lan_name_edit.text if _lan_name_edit != null else "")
	var err := LanNetwork.join_game(address, port_value)
	if err != OK and LanNetwork.last_error.is_empty():
		_lan_status = "CANNOT JOIN HOST"
	_sync_lan_edit_visibility()
	queue_redraw()


func _on_lan_line_submitted(_text: String, index: int) -> void:
	if LanNetwork.phase != LanNetwork.Phase.IDLE:
		return
	if index == 0:
		_lan_handle_join()
	elif index == 2 and _lan_name_edit != null:
		LanNetwork.set_local_name(_lan_name_edit.text)
		_lan_name_edit.text = LanNetwork.local_name
		_lan_name_edit.release_focus()


func _lan_message() -> String:
	if not _lan_status.is_empty():
		return _lan_status
	if not LanNetwork.last_error.is_empty():
		return LanNetwork.last_error
	if LanNetwork.phase == LanNetwork.Phase.HOSTING:
		if LanNetwork.pending_peer_id != 0:
			return "CLIENT CONNECTING — HANDSHAKE..."
		return "HOSTING ON PORT %d — WAITING FOR CLIENT" % LanNetwork.port
	if LanNetwork.phase == LanNetwork.Phase.CONNECTING:
		return "CONNECTING TO %s:%d..." % [LanNetwork.host_ip, LanNetwork.port]
	if LanNetwork.phase == LanNetwork.Phase.LOBBY:
		return "CONNECTED — OFFICIAL CONFIG VERIFIED"
	return ""


func _lan_is_error_message() -> bool:
	return not _lan_status.is_empty() or (not LanNetwork.last_error.is_empty() and LanNetwork.phase == LanNetwork.Phase.IDLE)


func _lan_aircraft_name_for(id: String) -> String:
	var aircraft := GameConfig.get_official_aircraft(id)
	var display := str(aircraft.get("display_name", "")).strip_edges()
	return display if not display.is_empty() else id if not id.is_empty() else "NONE"


func _lan_local_col_x() -> float:
	return LAN_COL_LEFT_X if LanNetwork.role == LanNetwork.Role.HOST else LAN_COL_RIGHT_X


func _lan_remote_col_x() -> float:
	return LAN_COL_RIGHT_X if LanNetwork.role == LanNetwork.Role.HOST else LAN_COL_LEFT_X


func _lan_local_aircraft_rect() -> Rect2:
	return Rect2(_lan_local_col_x(), 740.0, LAN_COL_W, 88.0)


func _lan_local_ready_rect() -> Rect2:
	return Rect2(_lan_local_col_x(), 885.0, 320.0, 84.0)


func _lan_start_rect() -> Rect2:
	return _solo_start_rect()


func _gui_input_lan(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hover := ""
		if LanNetwork.phase == LanNetwork.Phase.IDLE:
			if LAN_HOST_BTN.has_point(event.position):
				hover = "host"
			elif LAN_JOIN_BTN.has_point(event.position):
				hover = "join"
			elif LAN_BACK_BTN.has_point(event.position):
				hover = "back"
		else:
			if LAN_BACK_BTN.has_point(event.position):
				hover = "leave"
			elif LanNetwork.can_select_aircraft() and _lan_local_aircraft_rect().has_point(event.position):
				hover = "aircraft"
			elif LanNetwork.can_toggle_ready() and _lan_local_ready_rect().has_point(event.position):
				hover = "ready"
			elif LanNetwork.role == LanNetwork.Role.HOST and LanNetwork.phase == LanNetwork.Phase.LOBBY and _lan_start_rect().has_point(event.position):
				hover = "start"
		if hover != _lan_hover:
			_lan_hover = hover
			queue_redraw()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if LanNetwork.phase == LanNetwork.Phase.IDLE:
			if LAN_HOST_BTN.has_point(event.position):
				_play_menu_click()
				_lan_handle_host()
				get_viewport().set_input_as_handled()
			elif LAN_JOIN_BTN.has_point(event.position):
				_play_menu_click()
				_lan_handle_join()
				get_viewport().set_input_as_handled()
			elif LAN_BACK_BTN.has_point(event.position):
				_play_menu_click()
				_lan_status = ""
				_return_to_main()
				get_viewport().set_input_as_handled()
			return
		if LAN_BACK_BTN.has_point(event.position):
			_play_menu_click()
			_lan_leave_session()
			get_viewport().set_input_as_handled()
			return
		if LanNetwork.can_select_aircraft() and _lan_local_aircraft_rect().has_point(event.position):
			_play_menu_click()
			_lan_hover = ""
			_open_solo_aircraft_picker(0, 2)
			get_viewport().set_input_as_handled()
			return
		if LanNetwork.can_toggle_ready() and _lan_local_ready_rect().has_point(event.position):
			_play_menu_click()
			_lan_status = ""
			LanNetwork.request_local_ready(not LanNetwork.get_local_ready())
			_lan_hover = ""
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if LanNetwork.role == LanNetwork.Role.HOST and LanNetwork.phase == LanNetwork.Phase.LOBBY and _lan_start_rect().has_point(event.position):
			_play_menu_click()
			if LanNetwork.can_start_match():
				_lan_status = ""
				LanNetwork.start_match()
			_lan_hover = ""
			queue_redraw()
			get_viewport().set_input_as_handled()


func _draw_lan_button(rect: Rect2, label: String, hint: String, hovered: bool, white: Color, light: Color, dim: Color) -> void:
	if hovered:
		draw_rect(rect, Color(0.10, 0.12, 0.15, 1.0), true)
	draw_rect(rect, white if hovered else Color(0.45, 0.48, 0.54, 1.0), false, 3.0)
	var label_scale := 6.0
	UiFont.draw_top_left(self, label, Vector2(rect.position.x + 32.0, rect.position.y + (rect.size.y - UiFont.pixel_height(label_scale)) * 0.5), label_scale, white)
	if not hint.is_empty():
		var hint_scale := 3.0
		var hint_x := rect.end.x - 28.0 - UiFont.text_width(hint, hint_scale)
		UiFont.draw_top_left(self, hint, Vector2(hint_x, rect.position.y + (rect.size.y - UiFont.pixel_height(hint_scale)) * 0.5), hint_scale, light if hovered else dim)


func _draw_lan_aircraft_card(rect: Rect2, display_name: String, interactive: bool, hovered: bool, white: Color, light: Color, dim: Color) -> void:
	if interactive and hovered:
		draw_rect(rect, Color(0.10, 0.12, 0.15, 1.0), true)
	var border := white if (interactive and hovered) else (Color(0.45, 0.48, 0.54, 1.0) if interactive else Color(0.30, 0.33, 0.38, 1.0))
	draw_rect(rect, border, false, 3.0 if interactive else 2.0)
	var pixel_scale := 6.0
	var reserve := 160.0 if interactive else 0.0
	while pixel_scale > 3.0 and UiFont.text_width(display_name, pixel_scale) > rect.size.x - 44.0 - reserve:
		pixel_scale -= 0.2
	UiFont.draw_top_left(self, display_name, Vector2(rect.position.x + 24.0, rect.position.y + (rect.size.y - UiFont.pixel_height(pixel_scale)) * 0.5), pixel_scale, white if interactive else light)
	if interactive:
		var hint := "SELECT"
		var hint_scale := 2.5
		var hint_x := rect.end.x - 22.0 - UiFont.text_width(hint, hint_scale)
		UiFont.draw_top_left(self, hint, Vector2(hint_x, rect.position.y + (rect.size.y - UiFont.pixel_height(hint_scale)) * 0.5), hint_scale, light if hovered else dim)


func _draw_lan_back_label(label: String, hovered: bool, white: Color, light: Color) -> void:
	if hovered:
		_draw_text(">", Vector2(465.0, 1126.0), 6.0, white)
	_draw_text(label, Vector2(535.0, 1126.0), 6.0, white if hovered else light)


func _draw_lan_setup(white: Color, light: Color, dim: Color, heading: Color) -> void:
	_draw_text("LAN", Vector2(485.0, 388.0), 8.0, white)
	draw_line(Vector2(1280.0, 390.0), Vector2(1280.0, 1240.0), Color(0.24, 0.27, 0.31, 1.0), 2.0, false)
	_draw_text("YOUR NAME", Vector2(485.0, 468.0), 3.0, heading)
	_draw_lan_button(LAN_HOST_BTN, "HOST A LOBBY", "SHARE IP + PORT", _lan_hover == "host", white, light, dim)
	_draw_text("JOIN A HOST", Vector2(485.0, 742.0), 5.0, white)
	_draw_text("HOST IP", Vector2(485.0, 786.0), 3.0, heading)
	_draw_text("PORT", Vector2(1010.0, 786.0), 3.0, heading)
	_draw_lan_button(LAN_JOIN_BTN, "JOIN LOBBY", "ENTER HOST IP + PORT", _lan_hover == "join", white, light, dim)
	var message := _lan_message()
	if not message.is_empty():
		_draw_text(message, Vector2(485.0, 1054.0), 3.5, Color(1.0, 0.45, 0.45, 1.0) if _lan_is_error_message() else light)
	else:
		_draw_text("DIRECT IP · UDP / ENET · DEFAULT PORT %d" % LanNetwork.DEFAULT_PORT, Vector2(485.0, 1054.0), 3.0, dim)
	_draw_lan_back_label("BACK", _lan_hover == "back", white, light)
	# Right information panel.
	_draw_text("LAN 1V1", Vector2(1350.0, 500.0), 6.0, white)
	var info := [
		"HUMAN VS HUMAN",
		"DIRECT IP · HOST-AUTHORITATIVE",
		"OFFICIAL CONFIG ONLY",
		"SAME VERSION + OFFICIAL DATA",
		"REQUIRED ON BOTH SIDES",
	]
	for i in range(info.size()):
		_draw_text(info[i], Vector2(1350.0, 592.0 + i * 56.0), 4.0, light if i > 0 else white)
	_draw_text("YOUR IPv4", Vector2(1350.0, 900.0), 4.0, heading)
	var addresses := _lan_ipv4_cache
	if addresses.is_empty():
		_draw_text("NO LAN IPv4 FOUND — SAME PC USE 127.0.0.1", Vector2(1350.0, 958.0), 3.0, dim)
	else:
		for i in range(mini(addresses.size(), 3)):
			_draw_text(addresses[i], Vector2(1350.0, 958.0 + i * 48.0), 4.0, light)
	_draw_text("HOST: SHARE THE ADDRESS ABOVE", Vector2(1350.0, 1146.0), 3.0, dim)
	_draw_text("JOIN: ENTER THE HOST ADDRESS", Vector2(1350.0, 1192.0), 3.0, dim)


func _draw_lan_session(white: Color, light: Color, dim: Color, heading: Color) -> void:
	var phase := LanNetwork.phase
	var is_host := LanNetwork.role == LanNetwork.Role.HOST
	_draw_text("LAN LOBBY" if phase == LanNetwork.Phase.LOBBY else "LAN SESSION", Vector2(485.0, 410.0), 8.0, white)
	draw_line(Vector2(1280.0, 390.0), Vector2(1280.0, 1240.0), Color(0.24, 0.27, 0.31, 1.0), 2.0, false)
	var message := _lan_message()
	if not message.is_empty():
		_draw_text(message, Vector2(485.0, 492.0), 3.5, Color(1.0, 0.45, 0.45, 1.0) if _lan_is_error_message() else light)
	if is_host:
		var addresses := _lan_ipv4_cache
		var ip_text := " / ".join(addresses) if not addresses.is_empty() else "127.0.0.1 (SAME PC ONLY)"
		_draw_text("YOUR IPv4: %s   ·   PORT %d" % [ip_text, LanNetwork.port], Vector2(1350.0, 410.0), 3.0, heading)
	else:
		_draw_text("HOST %s:%d" % [LanNetwork.host_ip, LanNetwork.port], Vector2(1350.0, 410.0), 3.0, heading)
	if phase == LanNetwork.Phase.CONNECTING:
		_draw_text("WAITING FOR HOST RESPONSE...", Vector2(485.0, 610.0), 4.0, dim)
	elif phase == LanNetwork.Phase.HOSTING or phase == LanNetwork.Phase.LOBBY:
		if phase == LanNetwork.Phase.LOBBY:
			for host_side in range(2):
				var is_host_side := host_side == 0
				var col_x := LAN_COL_LEFT_X if is_host_side else LAN_COL_RIGHT_X
				var local_side := is_host == is_host_side
				var player_display_name := LanNetwork.get_host_display_name() if is_host_side else LanNetwork.get_client_display_name()
				var name_text := player_display_name + (Loc.t(" (YOU)") if local_side else "")
				var name_scale := 5.0
				while name_scale > 3.4 and UiFont.text_width(name_text, name_scale) > LAN_COL_W - 8.0:
					name_scale -= 0.1
				_draw_text(name_text, Vector2(col_x, 628.0), name_scale, white)
				var role_text := ("HOST" if is_host_side else "CLIENT") + (" · YOU" if local_side else "")
				_draw_text(role_text, Vector2(col_x, 672.0), 2.8, heading)
				_draw_text("AIRCRAFT", Vector2(col_x, 710.0), 3.0, heading)
				var aircraft_id := LanNetwork.host_aircraft_id if is_host_side else LanNetwork.client_aircraft_id
				var aircraft_rect := Rect2(col_x, 740.0, LAN_COL_W, 88.0)
				var interactive := local_side and LanNetwork.can_select_aircraft()
				var hovered := interactive and _lan_hover == "aircraft"
				_draw_lan_aircraft_card(aircraft_rect, _lan_aircraft_name_for(aircraft_id), interactive, hovered, white, light, dim)
				_draw_text("READY", Vector2(col_x, 860.0), 3.0, heading)
				if local_side:
					var ready_rect := _lan_local_ready_rect()
					var ready_hovered := _lan_hover == "ready"
					if ready_hovered:
						draw_rect(ready_rect, Color(0.10, 0.12, 0.15, 1.0), true)
					var local_ready := LanNetwork.get_local_ready()
					draw_rect(ready_rect, white if ready_hovered else Color(0.45, 0.48, 0.54, 1.0), false, 3.0)
					var ready_label := "CANCEL READY" if local_ready else "READY"
					var ready_scale := 4.0
					UiFont.draw_top_left(self, ready_label, Vector2(ready_rect.position.x + (ready_rect.size.x - UiFont.text_width(ready_label, ready_scale)) * 0.5, ready_rect.position.y + (ready_rect.size.y - UiFont.pixel_height(ready_scale)) * 0.5), ready_scale, Color(0.72, 0.90, 0.78, 1.0) if local_ready else white)
				else:
					var remote_ready := LanNetwork.client_ready if is_host_side else LanNetwork.host_ready
					_draw_text("READY" if remote_ready else "NOT READY", Vector2(col_x, 900.0), 4.5, Color(0.72, 0.90, 0.78, 1.0) if remote_ready else dim)
			_draw_text("SELECT AIRCRAFT TO CHANGE IT (UNREADIES YOUR SLOT)", Vector2(485.0, 1020.0), 3.0, dim)
			_draw_text("HOST-AUTHORITATIVE 1V1 · RESULT 10s AFTER ENEMY DOWN", Vector2(485.0, 1062.0), 3.0, dim)
			if is_host:
				var start_rect := _lan_start_rect()
				var start_enabled := LanNetwork.can_start_match()
				var start_hovered := _lan_hover == "start"
				if start_hovered and start_enabled:
					draw_rect(start_rect, Color(0.10, 0.12, 0.15, 1.0), true)
				draw_rect(start_rect, white if start_hovered and start_enabled else (white if start_enabled else Color(0.36, 0.38, 0.42, 1.0)), false, 3.0)
				var start_width := UiFont.text_width("START", 8.0)
				UiFont.draw_top_left(self, "START", start_rect.position + Vector2((start_rect.size.x - start_width) * 0.5, (start_rect.size.y - UiFont.pixel_height(8.0)) * 0.5), 8.0, white if start_enabled else Color(0.45, 0.48, 0.54, 1.0))
			else:
				_draw_text("WAITING FOR HOST TO START", Vector2(1535.0, 1240.0), 4.0, light if LanNetwork.both_ready() else dim)
		else:
			# Host waiting for (or handshaking) the client.
			var host_name_text := LanNetwork.get_host_display_name() + " (YOU)"
			var host_name_scale := 5.0
			while host_name_scale > 3.4 and UiFont.text_width(host_name_text, host_name_scale) > LAN_COL_W - 8.0:
				host_name_scale -= 0.1
			_draw_text(host_name_text, Vector2(LAN_COL_LEFT_X, 628.0), host_name_scale, white)
			_draw_text("HOST · YOU", Vector2(LAN_COL_LEFT_X, 672.0), 2.8, heading)
			_draw_text("AIRCRAFT", Vector2(LAN_COL_LEFT_X, 710.0), 3.0, heading)
			var local_rect := _lan_local_aircraft_rect()
			var can_select := LanNetwork.can_select_aircraft()
			_draw_lan_aircraft_card(local_rect, _lan_aircraft_name_for(LanNetwork.host_aircraft_id), can_select, can_select and _lan_hover == "aircraft", white, light, dim)
			_draw_text("CLIENT", Vector2(LAN_COL_RIGHT_X, 645.0), 5.0, dim)
			_draw_text("WAITING FOR CLIENT..." if LanNetwork.pending_peer_id == 0 else "CLIENT CONNECTING — HANDSHAKE...", Vector2(LAN_COL_RIGHT_X, 762.0), 3.5, dim)
			_draw_text("READY CHECKS UNLOCK WHEN THE CLIENT JOINS", Vector2(LAN_COL_LEFT_X, 860.0), 3.0, dim)
	_draw_lan_back_label("LEAVE", _lan_hover == "leave", white, light)


func _draw_lan_page() -> void:
	var white := Color(0.94, 0.94, 0.94, 1.0)
	var light := Color(0.72, 0.75, 0.80, 1.0)
	var dim := Color(0.50, 0.53, 0.58, 1.0)
	var heading := Color(0.64, 0.70, 0.78, 1.0)
	if LanNetwork.phase == LanNetwork.Phase.IDLE:
		_draw_lan_setup(white, light, dim, heading)
	else:
		_draw_lan_session(white, light, dim, heading)
