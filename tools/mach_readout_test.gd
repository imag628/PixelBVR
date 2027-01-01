extends SceneTree

## HUD Mach suffix regression (2026-12-30):
## Mach 1.0 = global 1250 km/h; from 0.90 Mach onward (M#.##) replaces KM/H.

const PIXEL_SCALE := 6.0

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("MACH_READOUT ", "PASS " if condition else "FAIL ", message)


func _run() -> void:
	var loc: Node = root.get_node("Loc")
	var ui_font: Node = root.get_node("UiFont")
	var readout: Control = (load("res://scripts/flight_readout.gd") as GDScript).new()
	readout.pixel_scale = PIXEL_SCALE
	_check(GameConfig.SUPERSONIC_DRAG_START_KMH == 1250.0, "Mach 1.0 uses the global 1250 km/h wave-drag reference")

	loc.call("set_language", "en")
	_check(str(readout.call("_format_speed_text", 0.0)) == "SPD    0 KM/H", "zero speed has no Mach suffix")
	_check(str(readout.call("_format_speed_text", 1124.9)) == "SPD 1125 KM/H", "just below 0.90 Mach (even with rounded display speed) has no Mach suffix")
	_check(str(readout.call("_format_speed_text", 1125.0)) == "SPD 1125 (M0.90)", "exactly 0.90 Mach replaces KM/H with (M0.90)")
	_check(str(readout.call("_format_speed_text", 1250.0)) == "SPD 1250 (M1.00)", "1250 km/h replaces KM/H with (M1.00)")
	_check(str(readout.call("_format_speed_text", 1300.0)) == "SPD 1300 (M1.04)", "1300 km/h replaces KM/H with (M1.04)")
	_check(str(readout.call("_format_speed_text", 1500.0)) == "SPD 1500 (M1.20)", "1500 km/h replaces KM/H with (M1.20)")
	_check(str(readout.call("_format_speed_text", 1000.0)) == "SPD 1000 KM/H", "1000 km/h remains plain speed text")

	loc.call("set_language", "zh_CN")
	_check(str(readout.call("_format_speed_text", 1300.0)) == "速度 1300 (M1.04)", "Chinese HUD replaces KM/H with (M1.04) after the localized speed")

	# The replacement line uses the normal font scale and must stay inside the
	# widened 536 px FlightReadout column after its label indent.
	var indent := float(ui_font.call("text_width", "> ", PIXEL_SCALE))
	for language in ["en", "zh_CN"]:
		loc.call("set_language", language)
		var text := str(readout.call("_format_speed_text", 1500.0))
		var width := float(ui_font.call("text_width", text, PIXEL_SCALE))
		print("MACH_READOUT width ", language, " '", text, "' = ", width, " px (indent ", indent, ", column 536)")
		_check(width + indent <= 536.0, "%s Mach speed line at normal scale fits the widened FlightReadout column (width %.1f + indent %.1f <= 536)" % [language, width, indent])
	readout.free()
	print("MACH_READOUT RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
