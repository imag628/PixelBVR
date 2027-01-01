class_name ConfigEditor
extends RefCounted

## Field metadata, draft validation and file persistence for the CONFIG editor.
## All numeric leaves of the selected aircraft/missile JSON entry are listed in
## JSON order. `id` is shown read-only (renaming it would break references and
## required default ids). Apply writes only the selected custom entry back to
## the external user config file and reloads GameConfig; leaving without Apply
## never touches the file. Official presets are read-only and can be copied to
## a new custom entry instead.

const AIRCRAFT_META := {
	"id": {"kind": "readonly", "desc": "唯一标识符（只读）"},
	"display_name": {"kind": "string", "nonempty": true, "desc": "显示名称"},
	"description": {"kind": "string", "desc": "机型说明"},
	"visual.aircraft_sprite": {"kind": "string", "nonempty": true, "desc": "机体贴图资源路径"},
	"visual.afterburner_trail_rate": {"kind": "float", "min": 0.0, "max": 1000.0, "desc": "100%油门时的尾迹发射密度（加力×1.5）"},
	"flight.empty_ab_acceleration_kmh_s": {"kind": "float", "min": 0.01, "max": 500.0, "desc": "空挂加力加速度（km/h/s）"},
	"flight.dry_top_speed_kmh": {"kind": "float", "min": 1.0, "max": 10000.0, "desc": "干推力极速（km/h）"},
	"flight.ab_top_speed_kmh": {"kind": "float", "min": 1.0, "max": 10000.0, "desc": "加力极速（km/h）"},
	"flight.wave_drag_coeff": {"kind": "float", "min": 0.0, "max": 20.0, "desc": "超音速波阻系数（0 关闭）"},
	"flight.max_g": {"kind": "float", "min": 0.1, "max": 30.0, "desc": "最大可用过载（G）"},
	"flight.lift_corner_speed_kmh": {"kind": "float", "min": 1.0, "max": 10000.0, "desc": "最大升力拐点速度（km/h）"},
	"flight.low_speed_turn_rate_cap_deg_s": {"kind": "float", "min": 0.1, "max": 360.0, "desc": "低速转向角速度上限（°/s）"},
	"flight.full_turn_extra_drag": {"kind": "float", "min": 0.0, "max": 100.0, "desc": "满转过载附加阻力系数"},
	"flight.deep_stall_speed_kmh": {"kind": "float", "min": 0.1, "max": 5000.0, "desc": "深失速速度阈值（km/h）"},
	"flight.steer_rate_per_s": {"kind": "float", "min": 0.01, "max": 20.0, "desc": "操纵输入速率（每秒）"},
	"loadout.max_missile_count": {"kind": "int", "min": 0.0, "max": 100.0, "desc": "最大携带导弹数"},
	"loadout.missile_id": {"kind": "string", "nonempty": true, "missile_ref": true, "desc": "默认挂载导弹 ID"},
	"loadout.full_load_mass_increase": {"kind": "float", "min": 0.0, "max": 1.0, "desc": "满挂质量增加比例"},
	"loadout.full_load_ab_top_speed_kmh": {"kind": "float", "min": 1.0, "max": 10000.0, "desc": "满挂加力极速（km/h）"},
	"defense.hit_points": {"kind": "int", "min": 1.0, "max": 1000000.0, "desc": "机体血量（机炮伤害累计，归零击毁）"},
	"cannon.fire_rate_per_second": {"kind": "float", "min": 0.1, "max": 1000.0, "desc": "机炮射速（发/秒）"},
	"cannon.max_ammo": {"kind": "int", "min": 1.0, "max": 100000.0, "desc": "机炮最大弹药量"},
	"cannon.burst_duration_seconds": {"kind": "float", "min": 0.01, "max": 100.0, "desc": "持续射击满热时间（秒）"},
	"cannon.full_cool_seconds": {"kind": "float", "min": 0.01, "max": 100.0, "desc": "机炮完全冷却时间（秒）"},
	"cannon.reload_seconds": {"kind": "float", "min": 0.01, "max": 1000.0, "desc": "机炮装填时间（秒）"},
	"cannon.muzzle_speed_kmh": {"kind": "float", "min": 1.0, "max": 20000.0, "desc": "炮口初速（km/h）"},
	"cannon.bullet_lifetime_seconds": {"kind": "float", "min": 0.01, "max": 60.0, "desc": "机炮子弹存活时间（秒）"},
	"cannon.damage_per_hit": {"kind": "float", "min": 0.01, "max": 1000000.0, "desc": "机炮单发伤害"},
	"radar.search_range_km": {"kind": "float", "min": 0.1, "max": 1000.0, "desc": "雷达搜索距离（km）"},
	"radar.search_half_angle_deg": {"kind": "float", "min": 1.0, "max": 180.0, "desc": "雷达搜索半角（°）"},
	"radar.required_dv_min_kmh": {"kind": "float", "min": 0.0, "max": 1000000.0, "desc": "近距实际门限下限（q=1 无箔条，km/h）"},
	"radar.required_dv_max_kmh": {"kind": "float", "min": 0.0, "max": 1000000.0, "desc": "远距实际门限上限（q=1 无箔条，km/h）"},
	"radar.track_seconds": {"kind": "float", "min": 0.01, "max": 600.0, "desc": "雷达升二级连续满足时长（秒）"},
	"radar.drop_seconds": {"kind": "float", "min": 0.01, "max": 600.0, "desc": "雷达低质量降回一级时长（秒）"},
	"rcs": {"kind": "float", "min": 0.05, "max": 5.0, "desc": "雷达特征（RCS 质量系数，1 为基准；越高越容易被跟踪）"},
	"countermeasures.chaff_charges": {"kind": "int", "min": 0.0, "max": 1000.0, "desc": "箔条初始数量"},
	"countermeasures.chaff_replenish_seconds": {"kind": "float", "min": 0.0, "max": 600.0, "desc": "箔条补充间隔（秒，0 关闭）"},
}

const MISSILE_META := {
	"id": {"kind": "readonly", "desc": "唯一标识符（只读）"},
	"display_name": {"kind": "string", "nonempty": true, "desc": "显示名称"},
	"description": {"kind": "string", "desc": "导弹说明"},
	"visual.boost_sprite": {"kind": "string", "nonempty": true, "desc": "助推段贴图路径"},
	"visual.glide_sprite": {"kind": "string", "nonempty": true, "desc": "滑行段贴图路径"},
	"visual.trail_rate": {"kind": "float", "min": 0.0, "max": 1000.0, "desc": "尾迹发射速率"},
	"propulsion.power_seconds": {"kind": "float", "min": 0.01, "max": 600.0, "desc": "发动机工作时间（秒）"},
	"propulsion.boost_acceleration_kmh_s": {"kind": "float", "min": 0.01, "max": 5000.0, "desc": "助推加速度（km/h/s）"},
	"propulsion.drag_coeff": {"kind": "float", "min": 0.0, "max": 10.0, "desc": "空气阻力系数"},
	"propulsion.self_destruct_speed_kmh": {"kind": "float", "min": 0.0, "max": 10000.0, "desc": "自毁速度阈值（km/h）"},
	"agility.turn_g_normal": {"kind": "float", "min": 0.1, "max": 100.0, "desc": "正常转弯过载（G）"},
	"agility.turn_g_deadtime": {"kind": "float", "min": 0.0, "max": 100.0, "desc": "僵直期转弯过载（G）"},
	"agility.turn_deadtime_seconds": {"kind": "float", "min": 0.0, "max": 600.0, "desc": "转弯僵直时间（秒）"},
	"agility.turn_rate_cap_deg_s": {"kind": "float", "min": 0.1, "max": 720.0, "desc": "最大转弯角速度（°/s）"},
	"agility.lift_corner_speed_kmh": {"kind": "float", "min": 0.1, "max": 10000.0, "desc": "升力拐点速度（km/h）"},
	"agility.turn_drag_c": {"kind": "float", "min": 0.0, "max": 100.0, "desc": "转弯诱导阻力系数"},
	"seeker.range_km": {"kind": "float", "min": 0.1, "max": 1000.0, "desc": "导引头作用距离（km）"},
	"seeker.search_half_angle_deg": {"kind": "float", "min": 0.1, "max": 180.0, "desc": "自主搜索半角（°）"},
	"seeker.track_half_angle_deg": {"kind": "float", "min": 0.1, "max": 180.0, "desc": "跟踪半角（°）"},
	"lock_quality.quality_roll_min": {"kind": "float", "min": 0.01, "max": 100.0, "desc": "品控随机下限"},
	"lock_quality.quality_roll_max": {"kind": "float", "min": 0.01, "max": 100.0, "desc": "品控随机上限"},
	"lock_quality.required_dv_min_kmh": {"kind": "float", "min": 0.0, "max": 1000000.0, "desc": "近距实际门限下限（q=1 无箔条，km/h）"},
	"lock_quality.required_dv_max_kmh": {"kind": "float", "min": 0.0, "max": 1000000.0, "desc": "远距实际门限上限（q=1 无箔条，km/h）"},
	"lock_quality.low_quality_grace_seconds": {"kind": "float", "min": 0.0, "max": 600.0, "desc": "低质量宽限时间（秒）"},
	"warhead.fuse_radius_km": {"kind": "float", "min": 0.0, "max": 1000.0, "desc": "近炸引信作用半径（km）"},
	"warhead.proximity_fuse_enabled": {"kind": "bool", "desc": "启用近炸引信"},
}


static func metadata(list: int) -> Dictionary:
	return AIRCRAFT_META if list == 0 else MISSILE_META


static func _format_value(kind: String, value: Variant) -> String:
	match kind:
		"int":
			return str(int(round(float(value))))
		"float":
			return str(float(value))
		"bool":
			return "true" if bool(value) else "false"
		_:
			return str(value)


static func build_entries(list: int, item: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	_collect_entries("", item, list, entries)
	return entries


static func _collect_entries(prefix: String, source: Dictionary, list: int, entries: Array[Dictionary]) -> void:
	var meta := metadata(list)
	for key in source.keys():
		var path := str(key) if prefix.is_empty() else prefix + "." + str(key)
		var value: Variant = source[key]
		if typeof(value) == TYPE_DICTIONARY:
			_collect_entries(path, value as Dictionary, list, entries)
			continue
		var info: Dictionary = meta.get(path, {"kind": "string", "desc": path})
		var kind := str(info.get("kind", "float"))
		if kind == "readonly":
			kind = "readonly"
		elif kind != "string" and kind != "bool" and kind != "int":
			kind = "float"
		var text := _format_value(kind, value if kind != "readonly" else str(value))
		entries.append({
			"path": path,
			"desc": str(info.get("desc", path)),
			"kind": kind,
			"meta": info,
			"text": text,
			"original_text": text,
			"value": value if kind == "readonly" else (int(round(float(value))) if kind == "int" else (float(value) if kind == "float" else (bool(value) if kind == "bool" else str(value)))),
			"changed": false,
			"error": "",
		})


static func _in_range(info: Dictionary, value: float) -> bool:
	if info.has("min") and value < float(info["min"]):
		return false
	if info.has("max") and value > float(info["max"]):
		return false
	return true


static func _range_text(info: Dictionary) -> String:
	return "RANGE %s..%s" % [str(info.get("min", "-inf")), str(info.get("max", "+inf"))]


static func validate_entry(entry: Dictionary) -> bool:
	entry["error"] = ""
	var kind := str(entry.get("kind", "float"))
	var info: Dictionary = entry.get("meta", {})
	var text := str(entry.get("text", "")).strip_edges()
	entry["text"] = text
	if kind == "readonly":
		return true
	if kind == "string":
		if bool(info.get("nonempty", false)) and text.is_empty():
			entry["error"] = "REQUIRED"
			return false
		if bool(info.get("missile_ref", false)) and not GameConfig.get_missile_ids().has(text):
			entry["error"] = "UNKNOWN MISSILE ID"
			return false
		entry["value"] = text
		return true
	if kind == "bool":
		var lowered := text.to_lower()
		if lowered != "true" and lowered != "false":
			entry["error"] = "TRUE OR FALSE"
			return false
		entry["text"] = lowered
		entry["value"] = lowered == "true"
		return true
	if kind == "int":
		if not text.is_valid_int():
			entry["error"] = "INTEGER REQUIRED"
			return false
		var int_value := int(text)
		if not _in_range(info, float(int_value)):
			entry["error"] = _range_text(info)
			return false
		entry["text"] = str(int_value)
		entry["value"] = int_value
		return true
	if not text.is_valid_float():
		entry["error"] = "NUMBER REQUIRED"
		return false
	var float_value := float(text)
	if not is_finite(float_value):
		entry["error"] = "NUMBER REQUIRED"
		return false
	if not _in_range(info, float_value):
		entry["error"] = _range_text(info)
		return false
	entry["value"] = float_value
	return true


static func _find_entry(entries: Array[Dictionary], path: String) -> Dictionary:
	for entry in entries:
		if str(entry.get("path", "")) == path:
			return entry
	return {}


static func _require_min_le_max(entries: Array[Dictionary], min_path: String, max_path: String) -> void:
	var low := _find_entry(entries, min_path)
	var high := _find_entry(entries, max_path)
	if low.is_empty() or high.is_empty():
		return
	if not str(low.get("error", "")).is_empty() or not str(high.get("error", "")).is_empty():
		return
	if float(low.get("value", 0.0)) > float(high.get("value", 0.0)):
		high["error"] = "MUST BE >= %s" % min_path.get_slice(".", min_path.get_slice_count(".") - 1)


## Revalidates every draft field plus cross-field ordering constraints.
## Returns {ok, message, index}; index is the first invalid row (or -1).
static func validate_all(list: int, entries: Array[Dictionary]) -> Dictionary:
	var first_index := -1
	var first_message := ""
	for i in range(entries.size()):
		var entry: Dictionary = entries[i]
		if str(entry.get("kind", "")) != "readonly":
			entry["changed"] = str(entry.get("text", "")) != str(entry.get("original_text", ""))
		if not validate_entry(entry) and first_index < 0:
			first_index = i
			first_message = "%s: %s" % [str(entry.get("path", "")), str(entry.get("error", ""))]
	if list == 1:
		_require_min_le_max(entries, "lock_quality.quality_roll_min", "lock_quality.quality_roll_max")
		_require_min_le_max(entries, "lock_quality.required_dv_min_kmh", "lock_quality.required_dv_max_kmh")
	elif list == 0:
		_require_min_le_max(entries, "radar.required_dv_min_kmh", "radar.required_dv_max_kmh")
	if list == 1 or list == 0:
		if first_index < 0:
			for i in range(entries.size()):
				var entry: Dictionary = entries[i]
				if not str(entry.get("error", "")).is_empty():
					first_index = i
					first_message = "%s: %s" % [str(entry.get("path", "")), str(entry.get("error", ""))]
					break
	return {"ok": first_index < 0, "message": first_message, "index": first_index}


static func has_changes(entries: Array[Dictionary]) -> bool:
	for entry in entries:
		if bool(entry.get("changed", false)):
			return true
	return false


static func _set_nested(target: Dictionary, parts: PackedStringArray, value: Variant) -> void:
	var cursor := target
	for i in range(parts.size() - 1):
		var part := str(parts[i])
		if not cursor.has(part) or typeof(cursor[part]) != TYPE_DICTIONARY:
			cursor[part] = {}
		cursor = cursor[part] as Dictionary
	cursor[str(parts[parts.size() - 1])] = value


## Writes only changed fields of the selected entry to the external config file,
## then hot-reloads GameConfig. If the reload reports errors the original file
## text is restored and the operation is reported as failed.
static func apply(list: int, item_id: String, entries: Array[Dictionary]) -> Dictionary:
	if _entry_is_official(list, item_id):
		return {"ok": false, "message": "OFFICIAL PRESET IS READ ONLY", "index": -1, "changed": false}
	var validation := validate_all(list, entries)
	if not bool(validation.get("ok", false)):
		return {"ok": false, "message": str(validation.get("message", "INVALID INPUT")), "index": int(validation.get("index", -1)), "changed": false}
	if not has_changes(entries):
		return {"ok": true, "message": "NO CHANGES", "index": -1, "changed": false}
	var path := GameConfig.get_aircraft_path() if list == 0 else GameConfig.get_missile_path()
	var original_text := FileAccess.get_file_as_string(path)
	if original_text.is_empty():
		return {"ok": false, "message": "CONFIG FILE UNREADABLE", "index": -1, "changed": false}
	var parsed: Variant = JSON.parse_string(original_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "message": "CONFIG FILE NOT JSON", "index": -1, "changed": false}
	var document := parsed as Dictionary
	var collection_key := "aircraft" if list == 0 else "missiles"
	var items: Variant = document.get(collection_key, null)
	if typeof(items) != TYPE_ARRAY:
		return {"ok": false, "message": "CONFIG ENTRY ARRAY MISSING", "index": -1, "changed": false}
	var target: Dictionary = {}
	for raw_item in (items as Array):
		if typeof(raw_item) == TYPE_DICTIONARY and str((raw_item as Dictionary).get("id", "")) == item_id:
			target = raw_item as Dictionary
			break
	if target.is_empty():
		return {"ok": false, "message": "CONFIG ENTRY NOT FOUND", "index": -1, "changed": false}
	for entry in entries:
		if not bool(entry.get("changed", false)) or str(entry.get("kind", "")) == "readonly":
			continue
		_set_nested(target, str(entry.get("path", "")).split("."), entry.get("value"))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "message": "CANNOT WRITE CONFIG", "index": -1, "changed": false}
	file.store_string(JSON.stringify(document, "\t", false, true) + "\n")
	file.close()
	GameConfig.reload()
	if not GameConfig.get_errors().is_empty():
		var restore := FileAccess.open(path, FileAccess.WRITE)
		if restore != null:
			restore.store_string(original_text)
			restore.close()
		GameConfig.reload()
		return {"ok": false, "message": "REJECTED BY CONFIG LOADER - RESTORED", "index": -1, "changed": false}
	return {"ok": true, "message": "APPLIED", "index": -1, "changed": true}


static func _entry_is_official(list: int, item_id: String) -> bool:
	return GameConfig.is_official_aircraft(item_id) if list == 0 else GameConfig.is_official_missile(item_id)


## Copies an unchanged official preset to a new custom entry appended to the
## local config file. Existing local entries and their user-edited descriptive
## fields are preserved. Returns {ok, id, message}.
static func copy_official_as_custom(list: int, source_id: String) -> Dictionary:
	return _copy_entry_as_custom(list, source_id, true)


## Copies a local custom entry to a new custom entry. Returns {ok, id, message}.
static func copy_custom_as_custom(list: int, source_id: String) -> Dictionary:
	return _copy_entry_as_custom(list, source_id, false)


static func _copy_entry_as_custom(list: int, source_id: String, from_official: bool) -> Dictionary:
	var source_entry: Dictionary
	if from_official:
		source_entry = GameConfig.get_official_aircraft(source_id) if list == 0 else GameConfig.get_official_missile(source_id)
		if source_entry.is_empty():
			return {"ok": false, "id": "", "message": "NOT AN OFFICIAL PRESET"}
	else:
		source_entry = GameConfig.get_aircraft(source_id) if list == 0 else GameConfig.get_missile(source_id)
		if source_entry.is_empty():
			return {"ok": false, "id": "", "message": "CONFIG ENTRY NOT FOUND"}
		if _entry_is_official(list, source_id):
			return {"ok": false, "id": "", "message": "USE OFFICIAL COPY"}
	var path := GameConfig.get_aircraft_path() if list == 0 else GameConfig.get_missile_path()
	var original_text := FileAccess.get_file_as_string(path)
	if original_text.is_empty():
		return {"ok": false, "id": "", "message": "CONFIG FILE UNREADABLE"}
	var parsed: Variant = JSON.parse_string(original_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "id": "", "message": "CONFIG FILE NOT JSON"}
	var document := parsed as Dictionary
	var collection_key := "aircraft" if list == 0 else "missiles"
	var items: Variant = document.get(collection_key, null)
	if typeof(items) != TYPE_ARRAY:
		return {"ok": false, "id": "", "message": "CONFIG ENTRY ARRAY MISSING"}
	var existing_ids: Dictionary = {}
	for raw_item in (items as Array):
		if typeof(raw_item) == TYPE_DICTIONARY:
			existing_ids[str((raw_item as Dictionary).get("id", ""))] = true
	var id_suffix := "_custom" if from_official else "_copy"
	var name_suffix := " CUSTOM" if from_official else " COPY"
	var new_id := source_id + id_suffix
	var suffix := 2
	while existing_ids.has(new_id) or _official_id_exists(list, new_id):
		new_id = "%s%s_%d" % [source_id, id_suffix, suffix]
		suffix += 1
	var new_entry := source_entry.duplicate(true)
	new_entry["id"] = new_id
	var display := str(new_entry.get("display_name", "")).strip_edges()
	if display.is_empty():
		display = source_id
	new_entry["display_name"] = display + name_suffix
	(items as Array).append(new_entry)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "id": "", "message": "CANNOT WRITE CONFIG"}
	file.store_string(JSON.stringify(document, "\t", false, true) + "\n")
	file.close()
	GameConfig.reload()
	if not GameConfig.get_errors().is_empty():
		var restore := FileAccess.open(path, FileAccess.WRITE)
		if restore != null:
			restore.store_string(original_text)
			restore.close()
		GameConfig.reload()
		return {"ok": false, "id": "", "message": "REJECTED BY CONFIG LOADER - RESTORED"}
	return {"ok": true, "id": new_id, "message": "CUSTOM COPY CREATED"}


## Deletes a local custom entry. Official presets (and local entries carrying an
## official id) are refused. Returns {ok, message}.
static func delete_custom_entry(list: int, item_id: String) -> Dictionary:
	if _entry_is_official(list, item_id) or _official_id_exists(list, item_id):
		return {"ok": false, "message": "OFFICIAL PRESET CANNOT BE DELETED"}
	if item_id == (GameConfig.DEFAULT_AIRCRAFT_ID if list == 0 else GameConfig.DEFAULT_MISSILE_ID):
		return {"ok": false, "message": "REQUIRED ENTRY CANNOT BE DELETED"}
	var path := GameConfig.get_aircraft_path() if list == 0 else GameConfig.get_missile_path()
	var original_text := FileAccess.get_file_as_string(path)
	if original_text.is_empty():
		return {"ok": false, "message": "CONFIG FILE UNREADABLE"}
	var parsed: Variant = JSON.parse_string(original_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "message": "CONFIG FILE NOT JSON"}
	var document := parsed as Dictionary
	var collection_key := "aircraft" if list == 0 else "missiles"
	var items: Variant = document.get(collection_key, null)
	if typeof(items) != TYPE_ARRAY:
		return {"ok": false, "message": "CONFIG ENTRY ARRAY MISSING"}
	var found_index := -1
	for i in range((items as Array).size()):
		var raw_item: Variant = (items as Array)[i]
		if typeof(raw_item) == TYPE_DICTIONARY and str((raw_item as Dictionary).get("id", "")) == item_id:
			found_index = i
			break
	if found_index < 0:
		return {"ok": false, "message": "CONFIG ENTRY NOT FOUND"}
	(items as Array).remove_at(found_index)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "message": "CANNOT WRITE CONFIG"}
	file.store_string(JSON.stringify(document, "\t", false, true) + "\n")
	file.close()
	GameConfig.reload()
	if not GameConfig.get_errors().is_empty():
		var restore := FileAccess.open(path, FileAccess.WRITE)
		if restore != null:
			restore.store_string(original_text)
			restore.close()
		GameConfig.reload()
		return {"ok": false, "message": "REJECTED BY CONFIG LOADER - RESTORED"}
	return {"ok": true, "message": "DELETED"}


static func _official_id_exists(list: int, item_id: String) -> bool:
	if list == 0:
		return not GameConfig.get_official_aircraft(item_id).is_empty()
	return not GameConfig.get_official_missile(item_id).is_empty()
