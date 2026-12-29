class_name GameSettings
extends RefCounted

## Persistent user settings for PixelBVR.
## Audio/display live in user://settings.cfg.
## Key bindings live in a human-editable file beside the game:
##   <game dir>/keybindings.cfg   (created automatically on first launch)
## Format:
##   [bindings]
##   move_up="W"
##   move_down="S"
##   move_left="A"
##   move_right="D"
##   fire="Space"
##   switch_weapon="F"
##   chaff="E"
##   reload="R"
## Key names use Godot's key names (W, Space, Up, Shift, F1, ...). Esc and
## Enter/Keypad Enter are reserved for pause/menu navigation and are never
## accepted as gameplay bindings. Restart the game after editing by hand.
## Legacy bindings found in an older user://settings.cfg are migrated when
## keybindings.cfg does not exist yet.

const USER_SETTINGS_PATH := "user://settings.cfg"
const RESERVED_KEYCODES := [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]

const ACTIONS := [
	{"action": "move_up", "label": "THROTTLE UP", "default": KEY_W},
	{"action": "move_down", "label": "THROTTLE DOWN", "default": KEY_S},
	{"action": "move_left", "label": "STEER LEFT", "default": KEY_A},
	{"action": "move_right", "label": "STEER RIGHT", "default": KEY_D},
	{"action": "fire", "label": "FIRE", "default": KEY_SPACE},
	{"action": "switch_weapon", "label": "SWITCH WEAPON", "default": KEY_F},
	{"action": "chaff", "label": "CHAFF", "default": KEY_E},
	{"action": "reload", "label": "RELOAD", "default": KEY_R},
	{"action": "radar_cycle", "label": "CYCLE TARGET", "default": KEY_Q},
	{"action": "radar_lock", "label": "LOCK TARGET", "default": KEY_X},
]

static var _loaded: bool = false
static var master_volume: float = 1.0
static var fullscreen: bool = false
## UI language: "zh_CN" (Simplified Chinese) or "en" (English). Missing from an
## older settings file means follow the OS locale; an explicit choice persists.
static var ui_language: String = "en"
## Touch steering: pressing/dragging in the battle area targets a world heading.
static var touch_mode: bool = false
## AI difficulty of the last chosen/played Classic 1v1 (0..3; default 1=Realistic).
static var last_classic_1v1_difficulty_index: int = 1
## Session-only diagnostic mode, toggled by Ctrl+Shift+D on the main menu.
## Deliberately never saved: a fresh game process always starts with debug OFF.
static var debug_mode: bool = false
## Always contains an effective keycode for every entry in ACTIONS after load.
static var bindings: Dictionary = {}


static func _loc() -> Node:
	# Runtime lookup keeps this static class usable from --script test entry
	# points, which compile before autoload names are injected.
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root.get_node_or_null("Loc")
	return null


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var android_default_touch := AndroidLayout.is_android_layout()
	master_volume = 1.0
	fullscreen = false
	var loc := _loc()
	ui_language = str(loc.call("system_language")) if loc != null else "en"
	touch_mode = android_default_touch
	last_classic_1v1_difficulty_index = 1
	debug_mode = false
	bindings.clear()
	var user_cfg := ConfigFile.new()
	var user_ok := user_cfg.load(USER_SETTINGS_PATH) == OK
	if user_ok:
		master_volume = clampf(float(user_cfg.get_value("audio", "master_volume", 1.0)), 0.0, 1.0)
		fullscreen = bool(user_cfg.get_value("video", "fullscreen", false))
		if loc != null:
			ui_language = str(loc.call("normalize_language", str(user_cfg.get_value("ui", "language", ui_language))))
		touch_mode = bool(user_cfg.get_value("controls", "touch_mode", android_default_touch))
		last_classic_1v1_difficulty_index = clampi(int(user_cfg.get_value("gameplay", "last_classic_1v1_difficulty", 1)), 0, 3)
	if AndroidLayout.is_preview_runtime():
		# The Windows preview build exists to show the Android touch layout;
		# always enable Touch Mode there even if the PC save has it disabled.
		touch_mode = true
	var key_path := GamePaths.keybindings_path()
	var key_cfg := ConfigFile.new()
	var key_ok := key_cfg.load(key_path) == OK
	if key_ok:
		_read_bindings_from_config(key_cfg)
	else:
		# First launch (or key file missing): seed defaults, then migrate any
		# legacy [bindings] saved by an older build in user://settings.cfg.
		for entry in ACTIONS:
			bindings[str(entry["action"])] = int(entry["default"])
		if user_ok and user_cfg.has_section("bindings"):
			for entry in ACTIONS:
				var action := str(entry["action"])
				if user_cfg.has_section_key("bindings", action):
					var raw := int(user_cfg.get_value("bindings", action, -1))
					if raw > 0 and not is_reserved_key(raw):
						bindings[action] = raw
		save_bindings()
	ensure_actions()
	apply_all()
	if loc != null:
		loc.call("set_language", ui_language)


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("ui", "language", ui_language)
	cfg.set_value("controls", "touch_mode", touch_mode)
	cfg.set_value("gameplay", "last_classic_1v1_difficulty", last_classic_1v1_difficulty_index)
	# Save is best-effort; failure must not interrupt the game.
	cfg.save(USER_SETTINGS_PATH)


static func set_ui_language(code: String) -> void:
	var loc := _loc()
	if loc != null:
		ui_language = str(loc.call("normalize_language", code))
		loc.call("set_language", ui_language)
	else:
		ui_language = "zh_CN" if code.to_lower().begins_with("zh") else "en"
	save_settings()


static func save_bindings() -> void:
	var cfg := ConfigFile.new()
	for entry in ACTIONS:
		var action := str(entry["action"])
		var keycode := int(bindings.get(action, int(entry["default"])))
		cfg.set_value("bindings", action, OS.get_keycode_string(keycode))
	var err := cfg.save(GamePaths.keybindings_path())
	if err != OK:
		push_warning("GameSettings: cannot write keybindings file: %s" % GamePaths.keybindings_path())


static func _read_bindings_from_config(cfg: ConfigFile) -> void:
	for entry in ACTIONS:
		var action := str(entry["action"])
		var fallback := int(entry["default"])
		var value: Variant = cfg.get_value("bindings", action, OS.get_keycode_string(fallback))
		bindings[action] = _parse_key_value(value, fallback)


static func _parse_key_value(value: Variant, fallback: int) -> int:
	var keycode := 0
	if value is int or value is float:
		keycode = int(value)
	elif value is String:
		var text := (value as String).strip_edges()
		if text.is_valid_int():
			keycode = int(text)
		else:
			keycode = int(OS.find_keycode_from_string(text))
	if keycode <= 0 or is_reserved_key(keycode):
		push_warning("GameSettings: invalid or reserved key '%s' in keybindings.cfg; using default" % str(value))
		return fallback
	return keycode


static func apply_all() -> void:
	apply_audio()
	apply_display()
	apply_bindings()


static func ensure_actions() -> void:
	load_settings_if_needed()
	for entry in ACTIONS:
		var action := str(entry["action"])
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	apply_bindings()


static func load_settings_if_needed() -> void:
	if not _loaded:
		load_settings()


static func _add_key_event(action: String, keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.keycode = keycode
	InputMap.action_add_event(action, ev)


static func _clear_action_key_events(action: String) -> void:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			InputMap.action_erase_event(action, ev)


static func is_reserved_key(keycode: int) -> bool:
	return RESERVED_KEYCODES.has(keycode)


static func get_action_key(action: String) -> int:
	if bindings.has(action):
		return int(bindings[action])
	for entry in ACTIONS:
		if str(entry["action"]) == action:
			return int(entry["default"])
	return 0


static func key_label(keycode: int) -> String:
	var text := OS.get_keycode_string(keycode)
	if text.is_empty():
		text = "KEY %d" % keycode
	return text.to_upper()


static func set_binding(action: String, keycode: int) -> bool:
	if is_reserved_key(keycode):
		return false
	var entry_found := false
	for entry in ACTIONS:
		if str(entry["action"]) == action:
			entry_found = true
			break
	if not entry_found:
		return false
	var old_key := get_action_key(action)
	if old_key == keycode:
		return true
	# If the new key was already used by another re-bindable action, swap that
	# action onto this action's old key so every action keeps a unique key.
	for entry in ACTIONS:
		var other := str(entry["action"])
		if other != action and get_action_key(other) == keycode:
			bindings[other] = old_key
	bindings[action] = keycode
	apply_bindings()
	save_bindings()
	return true


static func reset_bindings_to_defaults() -> void:
	bindings.clear()
	for entry in ACTIONS:
		bindings[str(entry["action"])] = int(entry["default"])
	apply_bindings()
	save_bindings()


static func apply_bindings() -> void:
	for entry in ACTIONS:
		var action := str(entry["action"])
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		_clear_action_key_events(action)
		_add_key_event(action, int(bindings.get(action, int(entry["default"]))))


static func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	apply_audio()


static func apply_audio() -> void:
	var idx := AudioServer.get_bus_index("Master")
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, master_volume <= 0.0001)
	if master_volume > 0.0001:
		AudioServer.set_bus_volume_db(idx, linear_to_db(master_volume))


static func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	apply_display()


static func set_touch_mode(enabled: bool) -> void:
	touch_mode = enabled


static func set_last_classic_1v1_difficulty(index: int) -> void:
	last_classic_1v1_difficulty_index = clampi(index, 0, 3)


static func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
