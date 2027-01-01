class_name GameConfig
extends RefCounted

## Difficulty selected on the solo menu for the next battle. CLI overrides win.
static var selected_ai_difficulty_index: int = 1
## Left-side AI difficulty used only by Debug → AI VS AI (right side keeps
## selected_ai_difficulty_index used by normal Classic 1v1).
static var selected_player_ai_difficulty_index: int = 1
## Per-battle aircraft choices. Solo page uses the default F-35A for both sides;
## Quickstart picks each side randomly from the available aircraft IDs.
static var selected_player_aircraft_id: String = DEFAULT_AIRCRAFT_ID
static var selected_ai_aircraft_id: String = DEFAULT_AIRCRAFT_ID
## True when the corresponding Solo selection came from the bundled official
## roster. MatchController turns it into a temporary runtime alias for battle.
static var selected_player_aircraft_official: bool = false
static var selected_ai_aircraft_official: bool = false
## Spectator/debug mode: both fighters are AI-controlled in the next battle.
## Session-only; normal Quickstart/Solo starts explicitly clear it.
static var ai_vs_ai_mode: bool = false
## Debug -> RADAR TEST: player (left) versus three straight-cruise, no-AI
## enemies on the right. Session-only; normal starts clear it.
static var radar_test_mode: bool = false
## Formal Classic 1v1 (Quickstart / Solo 1v1) now uses the new player radar +
## new AI radar path promoted from Debug -> NEW CLASSIC. LAN, local PvP,
## RADAR TEST, AI VS AI and 5v5 clear it and keep their own paths. A false
## value remains available as the legacy rollback/test switch.
static var new_mechanics_classic_mode: bool = true
## Formal local 5 VS 5: player + 4 AI vs 5 AI. Session-only; every other
## battle start clears it. 1v1 keeps its legacy radar/AI/result path.
static var five_v_five_mode: bool = false

## Aircraft and missile definitions come from user-editable JSON files in the
## game directory: <game dir>/config/aircraft.json and missiles.json.
## On first launch the bundled defaults are copied there automatically.
## If an external file is missing/invalid the bundled defaults are used for
## that collection, the problem is recorded and config_errors.txt is written
## beside the JSON files. Restart the game after editing the JSON files.
## The constants below are the intentionally fixed global rules; they must not
## be copied into either JSON file.

const BUNDLED_AIRCRAFT_PATH := "res://config/aircraft.json"
const BUNDLED_MISSILE_PATH := "res://config/missiles.json"
const OFFICIAL_AIRCRAFT_PATH := "res://official/aircraft.json"
const OFFICIAL_MISSILE_PATH := "res://official/missiles.json"
const CONFIG_ERROR_REPORT_NAME := "config_errors.txt"
const EXPECTED_SCHEMA_VERSION := 1
const DEFAULT_AIRCRAFT_ID := "f35a_current"
const DEFAULT_MISSILE_ID := "aim_120d"

# Global rules (fixed, not in JSON).
const THROTTLE_RATE_PERCENT_PER_SECOND := 100.0
const CANNON_PROXIMITY_FUSE_KM := 0.12
const BOUNDARY_LIMIT_SECONDS := 5.0
const RADAR_LOCK_TOLERANCE_SECONDS := 1.0
const RADAR_GHOST_FADE_SECONDS := 5.0
const LOCK_HUD_GHOST_FADE_SECONDS := 2.0
const SEEKER_GEOMETRIC_TOLERANCE_SECONDS := 1.0
const MISSILE_LAUNCH_COOLDOWN_SECONDS := 1.0
const CHAFF_RELEASE_COOLDOWN_SECONDS := 0.5
const LOCK_REQ_START_KM := 1.0
const LOCK_REQ_CURVE_POWER := 3.0
const DEEP_STALL_TIME_LIMIT_SECONDS := 5.0
const DEEP_STALL_LIFT_POWER := 4.0
const DEEP_STALL_RECOVERY_MARGIN_KMH := 10.0
const DEEP_STALL_RECOVERY_HOLD_SECONDS := 0.3
const DEEP_STALL_SHAKE_DEGREES := 3.0
const DEEP_STALL_SHAKE_HZ := 16.0
## Fixed supersonic wave-drag threshold (km/h) for every aircraft. Above this
## speed air drag is multiplied by W(v); aircraft JSON only stores the
## per-aircraft wave_drag_coeff multiplier (0 disables wave drag).
const SUPERSONIC_DRAG_START_KMH := 1250.0

static var _aircraft: Dictionary = {}
static var _missiles: Dictionary = {}
static var _official_aircraft: Dictionary = {}
static var _official_missiles: Dictionary = {}
## Battle-only aliases for canonical official selections (never written to disk).
static var _runtime_aircraft_aliases: Dictionary = {}
static var _runtime_missile_aliases: Dictionary = {}
## Battle-only aircraft aliases that came from the read-only official roster.
## Their loadout missiles resolve to the official missile snapshot as well.
static var _official_aircraft_aliases: Dictionary = {}
static var _loaded: bool = false
static var _errors: Array[String] = []
static var _using_bundled_fallback: bool = false
static var _aircraft_path: String = ""
static var _missile_path: String = ""


static func reload() -> void:
	_aircraft.clear()
	_missiles.clear()
	_official_aircraft.clear()
	_official_missiles.clear()
	_runtime_aircraft_aliases.clear()
	_runtime_missile_aliases.clear()
	_official_aircraft_aliases.clear()
	_errors.clear()
	_using_bundled_fallback = false
	var config_dir := GamePaths.user_config_dir()
	var mk_err := DirAccess.make_dir_recursive_absolute(config_dir)
	if mk_err != OK and not DirAccess.dir_exists_absolute(config_dir):
		_errors.append("cannot create config folder: %s" % config_dir)
	_aircraft_path = config_dir.path_join("aircraft.json")
	_missile_path = config_dir.path_join("missiles.json")
	var aircraft_created := _ensure_external_config(_aircraft_path, BUNDLED_AIRCRAFT_PATH)
	var missile_created := _ensure_external_config(_missile_path, BUNDLED_MISSILE_PATH)
	_read_with_fallback(_aircraft_path, "aircraft", _aircraft, aircraft_created)
	_read_with_fallback(_missile_path, "missiles", _missiles, missile_created)
	_load_official_configs()
	_loaded = true
	_write_error_report()
	for message in _errors:
		push_error("GameConfig: " + message)


## Official data is always read from the bundled read-only snapshot. It is
## separate from the editable singleplayer copy so LAN/online rules never use
## a player's local modifications.
static func _load_official_configs() -> void:
	var official_errors: Array[String] = []
	_read_entries(OFFICIAL_AIRCRAFT_PATH, "aircraft", _official_aircraft, official_errors)
	_validate_entries("aircraft", _official_aircraft, official_errors)
	_read_entries(OFFICIAL_MISSILE_PATH, "missiles", _official_missiles, official_errors)
	_validate_entries("missiles", _official_missiles, official_errors)
	for message in official_errors:
		_errors.append("official config: %s" % message)


static func _ensure_loaded() -> void:
	if not _loaded:
		reload()


## Returns true when a fresh copy was just created from the bundled defaults.
## The caller then parses the bundled path for this first launch so the game
## does not depend on immediately re-opening a brand-new absolute-path file.
static func _ensure_external_config(external_path: String, bundled_path: String) -> bool:
	var existing := FileAccess.open(external_path, FileAccess.READ)
	if existing != null:
		existing.close()
		return false
	var bundled_text := FileAccess.get_file_as_string(bundled_path)
	if bundled_text.is_empty():
		_errors.append("bundled config is unreadable: %s" % bundled_path)
		return false
	var parent := external_path.get_base_dir()
	var mk_err := DirAccess.make_dir_recursive_absolute(parent)
	if mk_err != OK and not DirAccess.dir_exists_absolute(parent):
		_errors.append("cannot create folder: %s" % parent)
		return false
	var file := FileAccess.open(external_path, FileAccess.WRITE)
	if file == null:
		_errors.append("cannot create editable config: %s" % external_path)
		return false
	file.store_string(bundled_text)
	file.close()
	return true


static func _read_with_fallback(path: String, collection_key: String, target: Dictionary, use_bundled_first: bool = false) -> void:
	var fallback_path := BUNDLED_AIRCRAFT_PATH if collection_key == "aircraft" else BUNDLED_MISSILE_PATH
	if use_bundled_first:
		var initial_errors: Array[String] = []
		var initial_entries: Dictionary = {}
		_read_entries(fallback_path, collection_key, initial_entries, initial_errors)
		_validate_entries(collection_key, initial_entries, initial_errors)
		if initial_errors.is_empty():
			target.merge(initial_entries, true)
			return
		for message in initial_errors:
			_errors.append("%s: initial bundled config failed: %s" % [path, message])
	var external_errors: Array[String] = []
	var external_entries: Dictionary = {}
	_read_entries(path, collection_key, external_entries, external_errors)
	_validate_entries(collection_key, external_entries, external_errors)
	if external_errors.is_empty():
		target.merge(external_entries, true)
		return
	for message in external_errors:
		_errors.append("%s: %s (using built-in defaults)" % [path, message])
	var bundled_errors: Array[String] = []
	var bundled_entries: Dictionary = {}
	_read_entries(fallback_path, collection_key, bundled_entries, bundled_errors)
	_validate_entries(collection_key, bundled_entries, bundled_errors)
	if bundled_errors.is_empty():
		target.merge(bundled_entries, true)
		_using_bundled_fallback = true
	else:
		for message in bundled_errors:
			_errors.append("%s: built-in fallback failed: %s" % [path, message])


static func _read_entries(path: String, collection_key: String, target: Dictionary, errors: Array[String]) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("missing config file: %s" % path)
		return
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("invalid JSON object")
		return
	var document := parsed as Dictionary
	var version := int(document.get("schema_version", -1))
	if version != EXPECTED_SCHEMA_VERSION:
		errors.append("schema_version must be %d (got %s)" % [EXPECTED_SCHEMA_VERSION, str(version)])
	var entries: Variant = document.get(collection_key, null)
	if typeof(entries) != TYPE_ARRAY:
		errors.append("must contain an array '%s'" % collection_key)
		return
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			errors.append("contains a non-object entry")
			continue
		var item := entry as Dictionary
		var id := str(item.get("id", ""))
		if id.is_empty():
			errors.append("contains an entry without id")
			continue
		if target.has(id):
			errors.append("duplicate id '%s'" % id)
			continue
		target[id] = item


static func _validate_entries(collection_key: String, target: Dictionary, errors: Array[String]) -> void:
	if target.is_empty():
		errors.append("contains no valid '%s' entries" % collection_key)
		return
	if collection_key == "aircraft" and not target.has(DEFAULT_AIRCRAFT_ID):
		errors.append("missing required aircraft id '%s'" % DEFAULT_AIRCRAFT_ID)
	if collection_key == "missiles" and not target.has(DEFAULT_MISSILE_ID):
		errors.append("missing required missile id '%s'" % DEFAULT_MISSILE_ID)


static func _write_error_report() -> void:
	var report_path := GamePaths.user_config_dir().path_join(CONFIG_ERROR_REPORT_NAME)
	if _errors.is_empty():
		DirAccess.remove_absolute(report_path)
		return
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file == null:
		return
	var lines := PackedStringArray()
	lines.append("PixelBVR config errors")
	lines.append("The game is using built-in defaults for any invalid file.")
	lines.append("Fix the JSON files in this folder and restart the game.")
	lines.append("")
	for message in _errors:
		lines.append(message)
	file.store_string("\n".join(lines) + "\n")
	file.close()


static func get_aircraft(id: String) -> Dictionary:
	_ensure_loaded()
	if _runtime_aircraft_aliases.has(id):
		return (_runtime_aircraft_aliases[id] as Dictionary).duplicate(true)
	return (_aircraft.get(id, {}) as Dictionary).duplicate(true)


## Registers a battle-scoped canonical aircraft config under a unique alias id.
## Used by Solo's official-roster selection so a modified local entry with the
## same original id cannot shadow the official preset. Not persisted. With
## official_source=true, its loadout missile also resolves from the official
## missile snapshot (registered lazily as a runtime missile alias).
static func register_runtime_aircraft_alias(alias_id: String, config: Dictionary, official_source: bool = false) -> void:
	_runtime_aircraft_aliases[alias_id] = config.duplicate(true)
	if official_source:
		_official_aircraft_aliases[alias_id] = true
	else:
		_official_aircraft_aliases.erase(alias_id)


static func clear_runtime_aircraft_aliases() -> void:
	_runtime_aircraft_aliases.clear()
	_runtime_missile_aliases.clear()
	_official_aircraft_aliases.clear()


static func get_missile(id: String) -> Dictionary:
	_ensure_loaded()
	if _runtime_missile_aliases.has(id):
		return (_runtime_missile_aliases[id] as Dictionary).duplicate(true)
	return (_missiles.get(id, {}) as Dictionary).duplicate(true)


static func get_aircraft_ids() -> Array:
	_ensure_loaded()
	return _aircraft.keys()


static func get_missile_ids() -> Array:
	_ensure_loaded()
	return _missiles.keys()


## Read-only official roster used by LAN/online mode and for official badges.
static func get_official_aircraft_ids() -> Array:
	_ensure_loaded()
	return _official_aircraft.keys()


static func get_official_missile_ids() -> Array:
	_ensure_loaded()
	return _official_missiles.keys()


static func get_official_aircraft(id: String) -> Dictionary:
	_ensure_loaded()
	return (_official_aircraft.get(id, {}) as Dictionary).duplicate(true)


static func has_official_aircraft(id: String) -> bool:
	_ensure_loaded()
	return _official_aircraft.has(id)


static func get_official_missile(id: String) -> Dictionary:
	_ensure_loaded()
	return (_official_missiles.get(id, {}) as Dictionary).duplicate(true)


static func has_official_missile(id: String) -> bool:
	_ensure_loaded()
	return _official_missiles.has(id)


## True when the local entry is an unmodified official preset for combat
## purposes. Purely descriptive/cosmetic top-level fields do not change the
## classification; any gameplay value difference makes the local entry custom.
static func is_official_aircraft(id: String) -> bool:
	_ensure_loaded()
	if not _official_aircraft.has(id) or not _aircraft.has(id):
		return false
	return _matches_official(_official_aircraft[id], _aircraft[id])


static func is_official_missile(id: String) -> bool:
	_ensure_loaded()
	if not _official_missiles.has(id) or not _missiles.has(id):
		return false
	return _matches_official(_official_missiles[id], _missiles[id])


static func _matches_official(official_entry: Dictionary, local_entry: Dictionary) -> bool:
	var official_copy := official_entry.duplicate(true)
	var local_copy := local_entry.duplicate(true)
	for key in ["description", "display_name", "visual"]:
		official_copy.erase(key)
		local_copy.erase(key)
	# sort_keys=true gives a stable comparison regardless of JSON key order.
	return JSON.stringify(official_copy, "", true, true) == JSON.stringify(local_copy, "", true, true)


static func get_errors() -> Array[String]:
	_ensure_loaded()
	return _errors.duplicate()


static func is_using_bundled_fallback() -> bool:
	_ensure_loaded()
	return _using_bundled_fallback


static func get_aircraft_path() -> String:
	return _aircraft_path


static func get_missile_path() -> String:
	return _missile_path


## Each aircraft mounts exactly one missile type: loadout.missile_id.
## Missing config falls back to the first missile definition.
static func get_missile_id_for_aircraft(aircraft_id: String) -> String:
	var aircraft := get_aircraft(aircraft_id)
	var loadout: Dictionary = aircraft.get("loadout", {})
	var missile_id := str(loadout.get("missile_id", ""))
	if _official_aircraft_aliases.has(aircraft_id) and _official_missiles.has(missile_id):
		var missile_alias := "__official_missile__" + missile_id
		_runtime_missile_aliases[missile_alias] = (_official_missiles[missile_id] as Dictionary).duplicate(true)
		return missile_alias
	if not missile_id.is_empty() and _missiles.has(missile_id):
		return missile_id
	var ids := get_missile_ids()
	if not ids.is_empty():
		return str(ids[0])
	return DEFAULT_MISSILE_ID
