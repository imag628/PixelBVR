extends Control

## Emitted whenever a menu button is activated: mouse click or keyboard
## confirmation (Enter/Space). Hover and W/S selection remain silent.
signal menu_clicked()

## Screen-space in-game pause menu. ESC pauses/resumes; W/S or Up/Down moves
## the selection; Enter/Space activates; the mouse can hover and left-click.
## While paused the tree is paused and only this ALWAYS-processing overlay runs.

const GLYPHS := {
	"A": ["01110", "10001", "11111", "10001", "10001"],
	"D": ["11110", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "11110", "10000", "11111"],
	"I": ["01110", "00100", "00100", "00100", "01110"],
	"M": ["10001", "11011", "10101", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001"],
	"P": ["11110", "10001", "11110", "10000", "10000"],
	"R": ["11110", "10001", "11110", "10010", "10001"],
	"S": ["01111", "10000", "01110", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "01110"],
	"X": ["10001", "01010", "00100", "01010", "10001"],
}

const BUTTON_LABELS := ["RESUME", "RESTART", "MAIN MENU"]
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const WINDOW_SIZE := Vector2(560.0, 456.0)
const WINDOW_BORDER_PX := 4.0
const BUTTON_SIZE := Vector2(380.0, 64.0)
const BUTTON_BORDER_PX := 2.0
const BUTTON_TOP_OFFSET := 150.0
const BUTTON_GAP := 22.0
const TITLE_PIXEL_SCALE := 8.0
const BUTTON_PIXEL_SCALE := 6.0

@export var ui_shake_path: NodePath
@export var player_path: NodePath

var _ui_shake: Node
var _player: Node2D
var _selected_index: int = 0
var _menu_open: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ui_shake = get_node_or_null(ui_shake_path)
	_player = get_node_or_null(player_path) as Node2D
	visible = false
	set_process(false)


func _input(event: InputEvent) -> void:
	# Once the player has been destroyed, the DeathMenu owns the modal input.
	if _player != null and not bool(_player.get("alive")):
		return
	if event is InputEventKey:
		if event.pressed and not event.echo:
			if _is_key(event, KEY_ESCAPE):
				_accept_event()
				if _menu_open:
					_resume_game()
				else:
					_open_menu()
				return
			if _menu_open:
				if _is_key(event, KEY_W) or _is_key(event, KEY_UP):
					_change_selection(-1)
					_accept_event()
				elif _is_key(event, KEY_S) or _is_key(event, KEY_DOWN):
					_change_selection(1)
					_accept_event()
				elif _is_key(event, KEY_ENTER) or _is_key(event, KEY_KP_ENTER) or _is_key(event, KEY_SPACE):
					_accept_event()
					_activate(_selected_index)
	else:
		if not _menu_open:
			return
		if event is InputEventMouseMotion:
			var hovered := _button_at(_local_mouse_position(event.position))
			if hovered >= 0 and hovered != _selected_index:
				_selected_index = hovered
				queue_redraw()
		elif event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				var clicked := _button_at(_local_mouse_position(event.position))
				if clicked >= 0:
					_selected_index = clicked
					queue_redraw()
					_activate(clicked)
				_accept_event()


func _is_key(event: InputEventKey, keycode: int) -> bool:
	return event.keycode == keycode or event.physical_keycode == keycode


func _accept_event() -> void:
	get_viewport().set_input_as_handled()


func _local_mouse_position(screen_position: Vector2) -> Vector2:
	# Event positions may be in the window content space while a stretched
	# viewport has its own scale/letterbox transform. Use the full canvas
	# transform so hover/click buttons stay correct at every window size.
	return get_global_transform_with_canvas().affine_inverse() * screen_position


func _change_selection(step: int) -> void:
	_selected_index = posmod(_selected_index + step, BUTTON_LABELS.size())
	queue_redraw()


func _open_menu() -> void:
	_menu_open = true
	_selected_index = 0
	visible = true
	get_tree().paused = true
	if _ui_shake != null and _ui_shake.has_method("reset_offset"):
		_ui_shake.call("reset_offset")
	queue_redraw()


func request_open_menu() -> void:
	## Shared entry point for the pause key and the touch pause button.
	if not _menu_open:
		_open_menu()


func _resume_game() -> void:
	_menu_open = false
	visible = false
	get_tree().paused = false
	queue_redraw()


func _activate(index: int) -> void:
	menu_clicked.emit()
	match index:
		0:
			_resume_game()
		1:
			_restart_game()
		2:
			_main_menu()


func _restart_game() -> void:
	_menu_open = false
	visible = false
	if _ui_shake != null and _ui_shake.has_method("reset_offset"):
		_ui_shake.call("reset_offset")
	get_tree().paused = false
	call_deferred("_reload_scene")


func _reload_scene() -> void:
	var error := get_tree().reload_current_scene()
	if error != OK:
		get_tree().change_scene_to_file("res://scenes/main.tscn")


func _main_menu() -> void:
	_menu_open = false
	visible = false
	if _ui_shake != null and _ui_shake.has_method("reset_offset"):
		_ui_shake.call("reset_offset")
	get_tree().paused = false
	# Deferred so the input event that activated this button has finished
	# before the battle scene (and this menu) is freed.
	call_deferred("_return_to_main_menu")


func _return_to_main_menu() -> void:
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func get_button_rect(index: int) -> Rect2:
	var window := _window_rect()
	return Rect2(
		window.position.x + (window.size.x - BUTTON_SIZE.x) * 0.5,
		window.position.y + BUTTON_TOP_OFFSET + float(index) * (BUTTON_SIZE.y + BUTTON_GAP),
		BUTTON_SIZE.x,
		BUTTON_SIZE.y
	)


func _button_at(point: Vector2) -> int:
	for index in range(BUTTON_LABELS.size()):
		if get_button_rect(index).has_point(point):
			return index
	return -1


func _window_rect() -> Rect2:
	var origin := ((size - WINDOW_SIZE) * 0.5).floor()
	return Rect2(origin, WINDOW_SIZE)


func _text_width(text: String, pixel_scale: float) -> float:
	if text.is_empty():
		return 0.0
	return (text.length() * 6.0 - 1.0) * pixel_scale


func _draw() -> void:
	if not _menu_open:
		return
	# Darken the whole game while keeping it faintly visible behind the menu.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.65))

	var window := _window_rect()
	draw_rect(window, GamePalette.BLACK)
	_draw_border(window, WINDOW_BORDER_PX, GamePalette.WHITE)

	var title := "PAUSED"
	var title_width := _text_width(title, TITLE_PIXEL_SCALE)
	_draw_text(
		title,
		Vector2(window.position.x + (window.size.x - title_width) * 0.5, window.position.y + 44.0),
		TITLE_PIXEL_SCALE,
		GamePalette.WHITE
	)

	for index in range(BUTTON_LABELS.size()):
		var rect := get_button_rect(index)
		var selected := index == _selected_index
		if selected:
			draw_rect(rect, GamePalette.WHITE)
		else:
			draw_rect(rect, GamePalette.BLACK)
			_draw_border(rect, BUTTON_BORDER_PX, GamePalette.WHITE)
		var label: String = BUTTON_LABELS[index]
		var label_width := _text_width(label, BUTTON_PIXEL_SCALE)
		var label_height := 5.0 * BUTTON_PIXEL_SCALE
		var label_origin := Vector2(
			rect.position.x + (rect.size.x - label_width) * 0.5,
			rect.position.y + (rect.size.y - label_height) * 0.5
		)
		_draw_text(label, label_origin, BUTTON_PIXEL_SCALE, GamePalette.BLACK if selected else GamePalette.WHITE)


func _draw_border(rect: Rect2, thickness: float, color: Color) -> void:
	draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, thickness), color)
	draw_rect(Rect2(rect.position.x, rect.end.y - thickness, rect.size.x, thickness), color)
	draw_rect(Rect2(rect.position.x, rect.position.y + thickness, thickness, maxf(rect.size.y - thickness * 2.0, 0.0)), color)
	draw_rect(Rect2(rect.end.x - thickness, rect.position.y + thickness, thickness, maxf(rect.size.y - thickness * 2.0, 0.0)), color)


func _draw_text(text: String, origin: Vector2, pixel_scale: float, color: Color) -> void:
	var cursor_x := origin.x
	for i in range(text.length()):
		var glyph: Array = GLYPHS.get(text[i], [])
		for row in range(glyph.size()):
			var bits: String = glyph[row]
			for col in range(bits.length()):
				if bits[col] == "1":
					draw_rect(Rect2(cursor_x + col * pixel_scale, origin.y + row * pixel_scale, pixel_scale, pixel_scale), color)
		cursor_x += 6.0 * pixel_scale
