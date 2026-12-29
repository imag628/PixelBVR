extends Node

## Central UI localization. Source strings written in the game are the lookup
## keys: the zh_CN table maps English source text to Chinese, and the en table
## maps Chinese source text (config field descriptions, official lore, etc.) to
## English. Internal ids, key names, model names and user-authored content are
## never changed by a lookup miss.

signal language_changed(language: String)

const TRANSLATION_PATH := "res://localization/ui.json"
const LANGUAGE_ZH := "zh_CN"
const LANGUAGE_EN := "en"

var _language: String = LANGUAGE_EN
var _tables: Dictionary = {}
var _dynamic_rules: Array = []


func _ready() -> void:
	_load_tables()
	_language = system_language()
	TranslationServer.set_locale(_language)


func _load_tables() -> void:
	_tables = {}
	if not FileAccess.file_exists(TRANSLATION_PATH):
		push_warning("Localization: missing %s" % TRANSLATION_PATH)
		return
	var file := FileAccess.open(TRANSLATION_PATH, FileAccess.READ)
	if file == null:
		push_warning("Localization: cannot open %s" % TRANSLATION_PATH)
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary):
		push_warning("Localization: invalid JSON in %s" % TRANSLATION_PATH)
		return
	_tables = parsed as Dictionary
	for locale in _tables.keys():
		if not (_tables[locale] is Dictionary):
			_tables.erase(locale)
	_build_dynamic_rules()


func _build_dynamic_rules() -> void:
	_dynamic_rules.clear()
	# [pattern, replacement]; replacement uses $1/$2 for captured text.
	var rules := [
		["^PLAYER (\\d+) WINS$", "玩家 $1 获胜"],
		["^PLAYER (\\d+)$", "玩家 $1"],
		["^SELECT (.+) AIRCRAFT$", "选择 $1 飞机"],
		["^PAGE  /  (.+)$", "页面  /  $1"],
		["^CONFIG-(.+)$", "配置-$1"],
		["^HOSTING ON PORT (\\d+) — WAITING FOR CLIENT$", "正在端口 $1 创建主机 — 等待客户端"],
		["^CONNECTING TO (.+):(\\d+)\\.\\.\\.$", "正在连接 $1:$2..."],
		["^DIRECT IP · UDP / ENET · DEFAULT PORT (\\d+)$", "直连 IP · UDP / ENET · 默认端口 $1"],
		["^YOUR IPv4: (.+)   ·   PORT (\\d+)$", "本机 IPv4: $1   ·   端口 $2"],
		["^HOST (.+):(\\d+)$", "主机 $1:$2"],
		["^CANNOT HOST ON PORT (\\d+) \\(ERROR (\\d+)\\)$", "无法在端口 $1 创建主机（错误 $2）"],
		["^CANNOT CONNECT TO (.+):(\\d+) \\(ERROR (\\d+)\\)$", "无法连接到 $1:$2（错误 $3）"],
		["^VERSION MISMATCH — HOST (.+), CLIENT (.+)$", "版本不匹配 — 主机 $1，客户端 $2"],
		["^RANGE (.+)\\.\\.(.+)$", "范围 $1..$2"],
		["^MUST BE >= (.+)$", "必须 >= $1"],
	]
	for rule in rules:
		var regex := RegEx.new()
		if regex.compile(str(rule[0])) == OK:
			_dynamic_rules.append([regex, str(rule[1])])


func system_language() -> String:
	var locale := OS.get_locale_language().to_lower()
	return LANGUAGE_ZH if locale.begins_with("zh") else LANGUAGE_EN


func normalize_language(code: String) -> String:
	return LANGUAGE_ZH if code.to_lower().begins_with("zh") else LANGUAGE_EN


func set_language(code: String) -> void:
	var normalized := normalize_language(code)
	if normalized == _language and TranslationServer.get_locale() == normalized:
		return
	_language = normalized
	TranslationServer.set_locale(_language)
	language_changed.emit(_language)


func get_language() -> String:
	return _language


func is_zh() -> bool:
	return _language == LANGUAGE_ZH


## Keyed lookup for dynamic/template strings. The key is also the English
## source text; the zh_CN table supplies its Chinese template. Missing keys
## fall back to the source text.
func t(source: String, args: Array = []) -> String:
	var table: Dictionary = _tables.get(_language, {})
	var translated := str(table.get(source, source))
	if args.is_empty():
		return translated
	return translated % args


## Display-time translation used by UiFont and the few direct-draw HUDs.
func tr_display(text: String) -> String:
	if text.is_empty():
		return text
	var table: Dictionary = _tables.get(_language, {})
	if table.has(text):
		return str(table[text])
	if _language == LANGUAGE_ZH:
		return _translate_dynamic_zh(text)
	return text


func _translate_dynamic_zh(text: String) -> String:
	# PvpConfig conflict message includes an action label; translate that part.
	var key_used := RegEx.new()
	if key_used.compile("^KEY USED BY PLAYER (\\d+): (.+)$") == OK:
		var match_used := key_used.search(text)
		if match_used != null:
			var action_text := t(match_used.get_string(2))
			return "按键已被玩家 %s 占用：%s" % [match_used.get_string(1), action_text]
	# Config editor validation first_message: "<field path>: <message>".
	var field_error := RegEx.new()
	if field_error.compile("^([a-z0-9_]+(?:\\.[a-z0-9_]+)+): (.+)$") == OK:
		var match_field := field_error.search(text)
		if match_field != null:
			return "%s：%s" % [match_field.get_string(1), tr_display(match_field.get_string(2))]
	for rule in _dynamic_rules:
		var regex: RegEx = rule[0]
		var found := regex.search(text)
		if found == null:
			continue
		var replacement: String = rule[1]
		for group_index in range(found.get_group_count(), 0, -1):
			replacement = replacement.replace("$%d" % group_index, found.get_string(group_index))
		return replacement
	return text
