extends Control

## Shared full-screen pause/result overlay for local PvP. Runs while the tree
## is paused so both halves show the same menu.

signal resume_requested
signal restart_requested
signal rematch_requested
signal change_aircraft_requested
signal main_menu_requested

enum Mode { HIDDEN, PAUSE, RESULT, MISSION, SQUAD_RESULT }

const TITLE_SCALE := 32.0
const BUTTON_SIZE := Vector2(700.0, 96.0)
const BUTTON_TOP_FRACTION := 0.70
const BUTTON_GAP := 24.0
const BUTTON_PIXEL_SCALE := 8.0
const BUTTON_BORDER_PX := 3.0
const PAUSE_FADE_SECONDS := 0.18
const RESULT_FADE_SECONDS := 0.55
const PAUSE_LABELS := ["RESUME", "REMATCH", "MAIN MENU"]
const RESULT_LABELS := ["REMATCH", "CHANGE AIRCRAFT", "MAIN MENU"]
const MISSION_LABELS := ["REMATCH", "MAIN MENU"]
const MISSION_LINES := ["MISSION", "ACCOMPLISHED"]

var _mode: int = Mode.HIDDEN
var _winner_index: int = 0
var _squad_victory: bool = false
var _selected_index: int = 0
var _hover_index: int = -1
var _labels: Array = []
var _fade_duration: float = 0.0
var _fade_elapsed: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	set_process_input(true)
	set_process(true)
	visible = false
	_labels = PAUSE_LABELS


func is_open() -> bool:
	return _mode != Mode.HIDDEN


func open_pause() -> void:
	_mode = Mode.PAUSE
	_labels = PAUSE_LABELS
	_selected_index = 0
	_hover_index = -1
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_begin_fade(PAUSE_FADE_SECONDS)
	grab_focus()
	queue_redraw()


func open_result(winner_index: int) -> void:
	_mode = Mode.RESULT
	_winner_index = clampi(winner_index, 0, 1)
	_labels = RESULT_LABELS
	_selected_index = 0
	_hover_index = -1
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_begin_fade(RESULT_FADE_SECONDS)
	grab_focus()
	queue_redraw()


func open_mission() -> void:
	_mode = Mode.MISSION
	_labels = MISSION_LABELS
	_selected_index = 0
	_hover_index = -1
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_begin_fade(RESULT_FADE_SECONDS)
	grab_focus()
	queue_redraw()


## 5 VS 5: single-line VICTORY / DEFEAT with the same REMATCH / MAIN MENU
## interaction as the 1v1 mission result.
func open_squad_result(victory: bool) -> void:
	_mode = Mode.SQUAD_RESULT
	_squad_victory = victory
	_labels = MISSION_LABELS
	_selected_index = 0
	_hover_index = -1
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_begin_fade(RESULT_FADE_SECONDS)
	grab_focus()
	queue_redraw()


func close_overlay() -> void:
	_mode = Mode.HIDDEN
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_index = -1
	_fade_duration = 0.0
	_fade_elapsed = 0.0
	modulate.a = 1.0
	queue_redraw()


func _begin_fade(duration: float) -> void:
	_fade_duration = maxf(duration, 0.001)
	_fade_elapsed = 0.0
	modulate.a = 0.0
	set_process(true)


func _process(delta: float) -> void:
	if _mode == Mode.HIDDEN:
		return
	if _fade_elapsed < _fade_duration:
		_fade_elapsed = minf(_fade_duration, _fade_elapsed + delta)
		modulate.a = clampf(_fade_elapsed / _fade_duration, 0.0, 1.0)


func _is_interactive() -> bool:
	return _mode != Mode.HIDDEN and _fade_elapsed >= _fade_duration


func get_button_rect(index: int) -> Rect2:
	var count := _labels.size()
	var total_h := float(count) * BUTTON_SIZE.y + float(maxi(count - 1, 0)) * BUTTON_GAP
	var top := size.y * BUTTON_TOP_FRACTION - total_h * 0.5 + 120.0
	return Rect2((size.x - BUTTON_SIZE.x) * 0.5, top + float(index) * (BUTTON_SIZE.y + BUTTON_GAP), BUTTON_SIZE.x, BUTTON_SIZE.y)


func _title() -> String:
	if _mode == Mode.RESULT:
		return Loc.t("PLAYER %d WINS", [_winner_index + 1])
	if _mode == Mode.MISSION:
		return "MISSION ACCOMPLISHED"
	if _mode == Mode.SQUAD_RESULT:
		return "VICTORY" if _squad_victory else "DEFEAT"
	return "PAUSED"


func _activates(index: int) -> void:
	if index < 0 or index >= _labels.size():
		return
	var label := str(_labels[index])
	close_overlay()
	match label:
		"RESUME":
			resume_requested.emit()
		"REMATCH":
			restart_requested.emit()
		"CHANGE AIRCRAFT":
			change_aircraft_requested.emit()
		"MAIN MENU":
			main_menu_requested.emit()


func _input(event: InputEvent) -> void:
	if _mode == Mode.HIDDEN or not _is_interactive():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := int(event.keycode)
		if key == KEY_ESCAPE or key == KEY_BACKSPACE:
			if _mode == Mode.PAUSE:
				close_overlay()
				resume_requested.emit()
			else:
				_selected_index = _labels.size() - 1
				_activates(_selected_index)
			get_viewport().set_input_as_handled()
		elif key == KEY_UP or key == KEY_W:
			_selected_index = posmod(_selected_index - 1, _labels.size())
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif key == KEY_DOWN or key == KEY_S:
			_selected_index = posmod(_selected_index + 1, _labels.size())
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			_activates(_selected_index)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		_hover_index = -1
		for index in range(_labels.size()):
			if get_button_rect(index).has_point(event.position):
				_hover_index = index
				break
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for index in range(_labels.size()):
			if get_button_rect(index).has_point(event.position):
				_selected_index = index
				_activates(index)
				break
		get_viewport().set_input_as_handled()


func _draw() -> void:
	if _mode == Mode.HIDDEN:
		return
	var mask_alpha := 0.80 if _mode == Mode.RESULT or _mode == Mode.MISSION or _mode == Mode.SQUAD_RESULT else 0.65
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, mask_alpha))
	if _mode == Mode.MISSION:
		var line_height := UiFont.pixel_height(TITLE_SCALE)
		var line_gap := 36.0
		var total_height := line_height * 2.0 + line_gap
		var top := (size.y - total_height) * 0.5 - 80.0
		for line_index in range(MISSION_LINES.size()):
			var line_text := str(MISSION_LINES[line_index])
			var line_width := UiFont.text_width(line_text, TITLE_SCALE)
			UiFont.draw_top_left(
				self,
				line_text,
				Vector2((size.x - line_width) * 0.5, top + float(line_index) * (line_height + line_gap)),
				TITLE_SCALE,
				GamePalette.WHITE
			)
	else:
		var title := _title()
		var title_width := UiFont.text_width(title, TITLE_SCALE)
		var title_height := UiFont.pixel_height(TITLE_SCALE)
		UiFont.draw_top_left(
			self,
			title,
			Vector2((size.x - title_width) * 0.5, (size.y - title_height) * 0.5 - 110.0),
			TITLE_SCALE,
			GamePalette.WHITE
		)
	for index in range(_labels.size()):
		var rect := get_button_rect(index)
		var selected := index == _selected_index or index == _hover_index
		if selected:
			draw_rect(rect, GamePalette.WHITE)
		else:
			draw_rect(rect, GamePalette.BLACK)
			_draw_border(rect, BUTTON_BORDER_PX, GamePalette.WHITE)
		var label := str(_labels[index])
		var label_width := UiFont.text_width(label, BUTTON_PIXEL_SCALE)
		var label_height := UiFont.pixel_height(BUTTON_PIXEL_SCALE)
		UiFont.draw_top_left(
			self,
			label,
			Vector2(rect.position.x + (rect.size.x - label_width) * 0.5, rect.position.y + (rect.size.y - label_height) * 0.5),
			BUTTON_PIXEL_SCALE,
			GamePalette.BLACK if selected else GamePalette.WHITE
		)


func _draw_border(rect: Rect2, thickness: float, color: Color) -> void:
	draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, thickness), color)
	draw_rect(Rect2(rect.position.x, rect.end.y - thickness, rect.size.x, thickness), color)
	draw_rect(Rect2(rect.position.x, rect.position.y + thickness, thickness, maxf(rect.size.y - thickness * 2.0, 0.0)), color)
	draw_rect(Rect2(rect.end.x - thickness, rect.position.y + thickness, thickness, maxf(rect.size.y - thickness * 2.0, 0.0)), color)
