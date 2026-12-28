class_name PvpConfig
extends RefCounted

## PC-only local Classic PvP configuration. P1/P2 key maps are independent
## from the single-player keybindings and are stored in keybindings_pvp.cfg.

const FILE_NAME := "keybindings_pvp.cfg"
const ACTIONS := ["move_up", "move_down", "move_left", "move_right", "fire", "switch_weapon", "chaff", "reload"]
const ACTION_LABELS := {
	"move_up": "THROTTLE UP", "move_down": "THROTTLE DOWN",
	"move_left": "STEER LEFT", "move_right": "STEER RIGHT",
	"fire": "FIRE", "switch_weapon": "SWITCH WEAPON",
	"chaff": "CHAFF", "reload": "RELOAD",
}
const P1_DEFAULTS := {
	"move_up": KEY_W, "move_down": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
	"fire": KEY_SPACE, "switch_weapon": KEY_F, "chaff": KEY_E, "reload": KEY_R,
}
const P2_DEFAULTS := {
	"move_up": KEY_I, "move_down": KEY_K, "move_left": KEY_J, "move_right": KEY_L,
	"fire": KEY_U, "switch_weapon": KEY_O, "chaff": KEY_P, "reload": KEY_H,
}

static var p1_aircraft_id: String = ""
static var p1_aircraft_official: bool = true
static var p2_aircraft_id: String = ""
static var p2_aircraft_official: bool = true
static var return_to_setup: bool = false
static var _bindings: Dictionary = {}
static var _loaded: bool = false


static func ensure_selections() -> void:
	if p1_aircraft_id.is_empty():
		p1_aircraft_id = str(GameConfig.selected_player_aircraft_id)
		p1_aircraft_official = bool(GameConfig.selected_player_aircraft_official)
	if p2_aircraft_id.is_empty():
		p2_aircraft_id = str(GameConfig.selected_ai_aircraft_id)
		p2_aircraft_official = bool(GameConfig.selected_ai_aircraft_official)
	if not _aircraft_exists(p1_aircraft_id, p1_aircraft_official):
		p1_aircraft_id = str(GameConfig.DEFAULT_AIRCRAFT_ID)
		p1_aircraft_official = true
	if not _aircraft_exists(p2_aircraft_id, p2_aircraft_official):
		p2_aircraft_id = str(GameConfig.DEFAULT_AIRCRAFT_ID)
		p2_aircraft_official = true


static func _aircraft_exists(id: String, official: bool) -> bool:
	if official:
		return not GameConfig.get_official_aircraft(id).is_empty()
	return not GameConfig.get_aircraft(id).is_empty()


static func load_bindings(force_reload: bool = false) -> void:
	if _loaded and not force_reload:
		return
	_loaded = true
	_bindings = {
		"player1": P1_DEFAULTS.duplicate(),
		"player2": P2_DEFAULTS.duplicate(),
	}
	var path := GamePaths.game_dir().path_join(FILE_NAME)
	var cfg := ConfigFile.new()
	var existing := cfg.load(path) == OK
	if existing:
		var candidate := {
			"player1": P1_DEFAULTS.duplicate(),
			"player2": P2_DEFAULTS.duplicate(),
		}
		for section in ["player1", "player2"]:
			for action in ACTIONS:
				var raw := str(cfg.get_value(section, action, ""))
				if raw.is_empty():
					continue
				var key := int(OS.find_keycode_from_string(raw))
				if key <= 0 or _is_reserved(key):
					candidate = {}
					break
				candidate[section][action] = key
			if candidate.is_empty():
				break
		if not candidate.is_empty() and _has_unique_keys(candidate):
			_bindings = candidate
	if not existing:
		save_bindings()


static func bindings_for(player_index: int) -> Dictionary:
	load_bindings()
	return (_bindings["player2"] if player_index == 1 else _bindings["player1"]).duplicate()


static func _section(player_index: int) -> String:
	return "player2" if player_index == 1 else "player1"


static func _has_unique_keys(candidate: Dictionary) -> bool:
	var used := {}
	for section in ["player1", "player2"]:
		for action in ACTIONS:
			var key := int(candidate[section][action])
			if _is_reserved(key) or used.has(key):
				return false
			used[key] = [section, action]
	return true


static func save_bindings() -> void:
	load_bindings()
	if _bindings.is_empty():
		return
	var cfg := ConfigFile.new()
	for section in ["player1", "player2"]:
		for action in ACTIONS:
			cfg.set_value(section, action, OS.get_keycode_string(int(_bindings[section][action])))
	cfg.save(GamePaths.game_dir().path_join(FILE_NAME))


static func save_binding(player_index: int, action: String, keycode: int) -> String:
	load_bindings()
	if not action in ACTIONS:
		return "UNKNOWN ACTION"
	if _is_reserved(keycode) or keycode <= 0:
		return "ESC AND ENTER ARE RESERVED"
	var section := _section(player_index)
	for other_section in ["player1", "player2"]:
		for other_action in ACTIONS:
			if other_section == section and other_action == action:
				continue
			if int(_bindings[other_section][other_action]) == keycode:
				var owner_index := 1 if other_section == "player1" else 2
				var owner_action := str(ACTION_LABELS.get(other_action, other_action))
				return "KEY USED BY PLAYER %d: %s" % [owner_index, owner_action]
	_bindings[section][action] = keycode
	save_bindings()
	return ""


static func reset_defaults() -> void:
	_loaded = true
	_bindings = {
		"player1": P1_DEFAULTS.duplicate(),
		"player2": P2_DEFAULTS.duplicate(),
	}
	save_bindings()


static func _is_reserved(key: int) -> bool:
	return key == KEY_ESCAPE or key == KEY_ENTER or key == KEY_KP_ENTER


static func apply_p1_to_input_map() -> Dictionary:
	load_bindings()
	var keys: Dictionary = _bindings["player1"]
	var backup := {}
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		backup[action] = InputMap.action_get_events(action)
		InputMap.action_erase_events(action)
		var ev := InputEventKey.new()
		ev.keycode = int(keys[action])
		InputMap.action_add_event(action, ev)
	return backup


static func restore_input_map(backup: Dictionary) -> void:
	for action in backup.keys():
		if not InputMap.has_action(str(action)):
			continue
		InputMap.action_erase_events(str(action))
		for event in backup[action]:
			InputMap.action_add_event(str(action), event)
