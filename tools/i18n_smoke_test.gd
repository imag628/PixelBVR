extends SceneTree

## Headless localization regression.
## Run: godot --headless --path <project> --script tools/i18n_smoke_test.gd

var failures: Array[String] = []
var loc: Node
var ui_font: Node


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("I18N ", "PASS" if condition else "FAIL ", message)


func _run() -> void:
	loc = root.get_node("Loc")
	ui_font = root.get_node("UiFont")
	_check(loc != null and ui_font != null, "localization and font autoloads exist")
	if loc == null or ui_font == null:
		_finish()
		return
	var system_locale := OS.get_locale_language().to_lower()
	var expected_system := "zh_CN" if system_locale.begins_with("zh") else "en"
	_check(str(loc.call("get_language")) == expected_system, "first-run language follows OS locale")

	var data_file := FileAccess.open("res://localization/ui.json", FileAccess.READ)
	_check(data_file != null, "localization table exists")
	var data = JSON.parse_string(data_file.get_as_text()) if data_file != null else {}
	var zh: Dictionary = data.get("zh_CN", {}) if data is Dictionary else {}
	var en: Dictionary = data.get("en", {}) if data is Dictionary else {}
	_check(zh.size() > 200, "Chinese table has broad UI coverage")
	_check(en.size() >= 60, "English table covers config metadata and source-Chinese UI")

	loc.call("set_language", "zh_CN")
	_check(str(loc.call("get_language")) == "zh_CN", "switch to zh_CN takes effect immediately")
	_check(str(loc.call("tr_display", "SETTINGS")) == "设置", "menu label translates to Chinese")
	_check(str(loc.call("tr_display", "LANGUAGE")) == "语言", "new language setting label translates")
	_check(str(loc.call("tr_display", "THROTTLE UP")) == "油门加", "keybinding action label translates")
	_check(str(loc.call("tr_display", "PLAYER 1 WINS")) == "玩家 1 获胜", "dynamic victory title translates")
	_check(str(loc.call("tr_display", "HOSTING ON PORT 7777 — WAITING FOR CLIENT")) == "正在端口 7777 创建主机 — 等待客户端", "dynamic LAN hosting status translates")
	_check(str(loc.call("tr_display", "CONNECTING TO 127.0.0.1:7777...")) == "正在连接 127.0.0.1:7777...", "dynamic LAN connecting status translates")
	_check(str(loc.call("tr_display", "YOUR IPv4: 192.168.1.2   ·   PORT 7777")) == "本机 IPv4: 192.168.1.2   ·   端口 7777", "dynamic IPv4/port text translates")
	_check(str(loc.call("tr_display", "HOST 192.168.1.2:7777")) == "主机 192.168.1.2:7777", "dynamic host endpoint translates")
	_check(str(loc.call("tr_display", "KEY USED BY PLAYER 1: THROTTLE UP")) == "按键已被玩家 1 占用：油门加", "PVP key conflict message translates")
	_check(str(loc.call("tr_display", "flight.max_g: NUMBER REQUIRED")) == "flight.max_g：请输入数字", "config field validation message translates while keeping path")
	_check(str(loc.call("tr_display", "RANGE 0.1..30.0")) == "范围 0.1..30.0", "config range message translates")
	_check(str(loc.call("tr_display", "MUST BE >= quality_roll_min")) == "必须 >= quality_roll_min", "config cross-field error translates")
	_check(str(loc.call("t", "PLAYER %d WINS", [2])) == "玩家 2 获胜", "template lookup handles dynamic args")
	_check(str(loc.call("t", "GUN  %3d", [100])) == "机炮  100", "HUD GUN readout translates")
	_check(str(loc.call("t", "CHF   %d", [20])) == "箔条   20", "HUD chaff readout translates")
	_check(str(loc.call("t", "STALL : %ds", [4])) == "失速 : 4s", "stall warning translates")
	_check(str(loc.call("t", "Back In %ds", [3])) == "返回内区 : 3s", "boundary warning translates")
	_check(str(loc.call("tr_display", "本机")) == "本机", "Chinese debug labels stay Chinese in Chinese mode")

	loc.call("set_language", "en")
	_check(str(loc.call("get_language")) == "en", "switch to English takes effect immediately")
	_check(str(loc.call("tr_display", "SETTINGS")) == "SETTINGS", "English keeps English menu labels")
	_check(str(loc.call("tr_display", "超级大肥电")) == "The legendary Big Fat Lightning.", "official aircraft description has English localization")
	_check(str(loc.call("tr_display", "老美常用的120D，不是区啊")) == "America's go-to 120D—not to be underestimated.", "official missile description has English localization")
	_check(str(loc.call("tr_display", "最大可用过载（G）")) == "Maximum available G load (G)", "config metadata description translates to English")
	_check(str(loc.call("tr_display", "近炸引信作用半径（km）")) == "Proximity fuse radius (km)", "second config metadata family translates to English")
	_check(str(loc.call("tr_display", "本机")) == "OWN AIRCRAFT", "debug view label translates to English")
	_check(str(loc.call("tr_display", "全图")) == "WHOLE MAP", "whole-map label translates to English")
	_check(str(loc.call("t", "PLAYER %d WINS", [1])) == "PLAYER 1 WINS", "English templates preserve placeholders")
	_check(str(loc.call("tr_display", "Target Destroyed")) == "Target Destroyed", "English HUD string remains unchanged")

	# English and Chinese measure differently through UiFont; both the measure
	# helper and draw helper share Loc, so layout widths follow the active locale.
	loc.call("set_language", "zh_CN")
	ui_font.call("_ensure_font")
	var zh_width := float(ui_font.call("text_width", "SETTINGS", 8.0))
	var zh_glyph_width := float(ui_font.call("text_width", "设置", 8.0))
	_check(absf(zh_width - zh_glyph_width) < 0.01, "UiFont width uses localized text")
	loc.call("set_language", "en")
	var en_width := float(ui_font.call("text_width", "SETTINGS", 8.0))
	_check(absf(en_width - zh_width) > 0.01, "switching language changes measured width for a translated label")
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print("I18N RESULT ALL PASS")
		quit(0)
	else:
		print("I18N RESULT FAIL ", failures.size())
		for failure in failures:
			print("  - ", failure)
		quit(1)
