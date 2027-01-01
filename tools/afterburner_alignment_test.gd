extends SceneTree

## Chinese afterburner label alignment regression (2026-12-30):
## "加力" is wider than English "AB"; right-align it so its right edge lines up
## with the GUN/CHF value column below while "油门" keeps its position.

const PIXEL_SCALE := 6.0

var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
	print("AFTERBURNER_ALIGN ", "PASS " if condition else "FAIL ", message)


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.01


func _run() -> void:
	var loc: Node = root.get_node("Loc")
	var ui_font: Node = root.get_node("UiFont")
	var readout: Control = (load("res://scripts/flight_readout.gd") as GDScript).new()
	readout.pixel_scale = PIXEL_SCALE
	var label_x := float(ui_font.call("text_width", "> ", PIXEL_SCALE))

	loc.call("set_language", "zh_CN")
	var zh: Dictionary = readout.call("_afterburner_layout")
	var zh_ab_width := float(ui_font.call("text_width", str(zh["ab"]), PIXEL_SCALE))
	var gun_right := label_x + float(ui_font.call("text_width", loc.call("t", "GUN  %3d", [100]), PIXEL_SCALE))
	var chf_right := label_x + float(ui_font.call("text_width", loc.call("t", "CHF   %d", [20]), PIXEL_SCALE))
	var old_ab_x := label_x + float(ui_font.call("text_width", loc.call("t", "THR   "), PIXEL_SCALE))
	_check(str(zh["prefix"]) == "油门" + "   ", "Chinese prefix is still 油门 with its original spacing")
	_check(str(zh["ab"]) == "加力", "Chinese afterburner text is 加力")
	_check(_near(float(zh["prefix_x"]), label_x), "油门 keeps its original left x (54)")
	_check(_near(float(zh["ab_x"]), 204.0), "加力 left x moves from 240 to 204 (36 px left)")
	_check(float(zh["ab_x"]) < old_ab_x and _near(old_ab_x - float(zh["ab_x"]), 36.0), "加力 moves 36 px left of the old sequential position")
	_check(_near(float(zh["ab_x"]) + zh_ab_width, float(zh["right_x"])), "加力 right edge reaches the common right column (300)")
	_check(_near(float(zh["right_x"]), gun_right) and _near(float(zh["right_x"]), chf_right), "加力 right edge aligns with GUN (100) and CHF (20) value columns below (x=300)")
	_check(_near(gun_right, 300.0) and _near(chf_right, 300.0), "Chinese GUN/CHF lower value columns both end at x=300")

	loc.call("set_language", "en")
	var en: Dictionary = readout.call("_afterburner_layout")
	_check(_near(float(en["ab_x"]), old_ab_x), "English AB keeps its original x (240)")
	_check(_near(float(en["right_x"]), float(zh["right_x"])), "English AB and Chinese 加力 share the same right column (300)")
	readout.free()
	print("AFTERBURNER_ALIGN RESULT ", "ALL PASS" if failures.is_empty() else "FAILURES: " + str(failures))
	quit(0 if failures.is_empty() else 1)
