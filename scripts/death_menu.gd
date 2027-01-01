extends Control

## Player-death menu: PlayerFighter emits destroyed -> wait death_delay_seconds
## (default 1 s) with the battle view/HUD still untouched -> hide battle HUD and
## linearly fade the whole SPLASHED menu in over fade_in_seconds (default 2 s)
## -> buttons become interactive. Same visual
## language as the pause menu (full-screen 65% black mask, white pixel
## typography, inverted selected button), with no window panel: a huge
## SPLASHED heading sits directly on the mask, with REMATCH / MAIN MENU lower down.
## The world keeps animating behind the mask
## so the death explosion can play, while the radar range dashes vanish with the
## explosion, the remaining non-frame battle HUD hides at fade start, and the
## BattleFrame stays visible behind the mask. Input is consumed by this modal menu. There is no
## window box: the huge SPLASHED title and buttons sit directly over the mask.

signal menu_clicked()

enum State { HIDDEN, DELAY, FADING, READY }

const GLYPHS := {
	"A": ["01110", "10001", "11111", "10001", "10001"],
	"D": ["11110", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "11110", "10000", "11111"],
	"H": ["10001", "10001", "11111", "10001", "10001"],
	"I": ["01110", "00100", "00100", "00100", "01110"],
	"L": ["10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001"],
	"P": ["11110", "10001", "11110", "10000", "10000"],
	"R": ["11110", "10001", "11110", "10010", "10001"],
	"S": ["01111", "10000", "01110", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "01110"],
	"X": ["10001", "01010", "00100", "01010", "10001"],
}

const TITLE := "SPLASHED"
const BUTTON_LABELS := ["REMATCH", "MAIN MENU"]
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const BUTTON_SIZE := Vector2(520.0, 96.0)
const BUTTON_BORDER_PX := 3.0
## Buttons sit low on the screen, independent of the centred title.
const BUTTON_TOP_FRACTION := 0.70
const BUTTON_GAP := 24.0
## Twice the previous 16px-per-pixel title: 160px tall, 1504px wide.
const TITLE_PIXEL_SCALE := 32.0
const BUTTON_PIXEL_SCALE := 8.0

## Root screen-space HUD Controls to hide when the Splashed fade starts. All
## aircraft-attached world markers hide immediately on explosion. BattleFrame
## intentionally stays visible behind the mask for the entire death flow.
## Left-side readouts remain behind the same dim mask too.
const BATTLE_HUD_NAMES := [
	"LockHud",
	"RadarReadoutHud",
	"GLoadReadout",
	"StallWarning",
	"BoundaryWarningHud",
	"DestroyedTargetNotice",
	"WeaponSwitchNotice",
]
const WORLD_ROOT_PATH := "BattleView/BattleViewport/World"
## Every aircraft-attached marker disappears together with the explosion.
const WORLD_MARKER_NAMES := ["RadarRangeIndicator", "RwrHud", "RadarRwrHud", "RadarMarksWorld", "CannonReticleHud", "LockBearing"]

@export var player_path: NodePath
@export var death_delay_seconds: float = 1.0
@export var fade_in_seconds: float = 2.0

var _player: Node2D
var _selected_index: int = 0
var _menu_open: bool = false
var _state: int = State.HIDDEN
var _state_time: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	modulate.a = 1.0
	set_process(false)
	_player = get_node_or_null(player_path) as Node2D
	if _player != null and _player.has_signal("destroyed"):
		_player.connect("destroyed", Callable(self, "_on_player_destroyed"))
	else:
		push_warning("DeathMenu: player / destroyed signal not found")


func _on_player_destroyed(_world_position: Vector2) -> void:
	# 5 VS 5 keeps the match alive after the human dies: SquadBattleController
	# takes over the camera/spectator flow and only team elimination ends it.
	if GameConfig.five_v_five_mode:
		return
	_begin_death_transition()


func _begin_death_transition() -> void:
	if _state != State.HIDDEN:
		return
	_hide_world_markers_immediately()
	_state = State.DELAY
	_state_time = 0.0
	_menu_open = false
	visible = false
	modulate.a = 1.0
	set_process(true)


func _begin_fade_in() -> void:
	_hide_battle_hud()
	_state = State.FADING
	_state_time = 0.0
	_menu_open = true
	_selected_index = 0
	visible = true
	modulate.a = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if _state == State.DELAY:
		_state_time += delta
		if _state_time >= maxf(death_delay_seconds, 0.0):
			_begin_fade_in()
	elif _state == State.FADING:
		_state_time += delta
		var fade_duration := maxf(fade_in_seconds, 0.001)
		var t := clampf(_state_time / fade_duration, 0.0, 1.0)
		modulate.a = t
		if t >= 1.0:
			_finish_fade_in()


func _finish_fade_in() -> void:
	_state = State.READY
	_state_time = 0.0
	modulate.a = 1.0
	_menu_open = true
	set_process(false)
	queue_redraw()


func _hide_battle_hud() -> void:
	var parent := get_parent()
	if parent == null:
		return
	for node_name in BATTLE_HUD_NAMES:
		var item := parent.get_node_or_null(NodePath(node_name)) as CanvasItem
		if item != null:
			item.visible = false


## All aircraft-attached world markers belong to the destroyed aircraft and
## disappear in the same call as its explosion, not at the death-delay/fade.
func _hide_world_markers_immediately() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var world := parent.get_node_or_null(NodePath(WORLD_ROOT_PATH))
	if world == null:
		return
	for node_name in WORLD_MARKER_NAMES:
		var marker := world.get_node_or_null(NodePath(node_name)) as CanvasItem
		if marker != null:
			marker.visible = false


func _input(event: InputEvent) -> void:
	if _state == State.HIDDEN:
		return
	if _state != State.READY:
		# During the 1 s death delay and the 2 s menu fade-in, swallow all input
		# so nothing else reacts while the menu is not interactive yet.
		_accept_event()
		return
	if not _menu_open:
		return
	if event is InputEventKey:
		if event.pressed and not event.echo:
			if _is_key(event, KEY_W) or _is_key(event, KEY_UP):
				_change_selection(-1)
			elif _is_key(event, KEY_S) or _is_key(event, KEY_DOWN):
				_change_selection(1)
			elif _is_key(event, KEY_ENTER) or _is_key(event, KEY_KP_ENTER) or _is_key(event, KEY_SPACE):
				_activate(_selected_index)
		_accept_event()
	elif event is InputEventMouseMotion:
		var hovered := _button_at(_local_mouse_position(event.position))
		if hovered >= 0 and hovered != _selected_index:
			_selected_index = hovered
			queue_redraw()
		_accept_event()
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
	return get_global_transform_with_canvas().affine_inverse() * screen_position


func _change_selection(step: int) -> void:
	_selected_index = posmod(_selected_index + step, BUTTON_LABELS.size())
	queue_redraw()


func _activate(index: int) -> void:
	menu_clicked.emit()
	match index:
		0:
			_restart_game()
		1:
			_main_menu()


func _restart_game() -> void:
	_menu_open = false
	visible = false
	_state = State.HIDDEN
	_state_time = 0.0
	modulate.a = 1.0
	set_process(false)
	if LanNetwork.match_active():
		LanNetwork.request_rematch()
		return
	get_tree().paused = false
	call_deferred("_reload_scene")


func _reload_scene() -> void:
	var error := get_tree().reload_current_scene()
	if error != OK:
		get_tree().change_scene_to_file("res://scenes/main.tscn")


func _main_menu() -> void:
	_menu_open = false
	visible = false
	_state = State.HIDDEN
	_state_time = 0.0
	modulate.a = 1.0
	set_process(false)
	get_tree().paused = false
	# Deferred so the input event that activated this button has finished
	# before the battle scene (and this menu) is freed.
	call_deferred("_return_to_main_menu")


func _return_to_main_menu() -> void:
	if LanNetwork.match_active():
		LanNetwork.leave()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func get_button_rect(index: int) -> Rect2:
	return Rect2(
		(size.x - BUTTON_SIZE.x) * 0.5,
		size.y * BUTTON_TOP_FRACTION + float(index) * (BUTTON_SIZE.y + BUTTON_GAP),
		BUTTON_SIZE.x,
		BUTTON_SIZE.y
	)


func _button_at(point: Vector2) -> int:
	for index in range(BUTTON_LABELS.size()):
		if get_button_rect(index).has_point(point):
			return index
	return -1


func _text_width(text: String, pixel_scale: float) -> float:
	return UiFont.text_width(text, pixel_scale)


func _draw() -> void:
	if not _menu_open:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.65))

	var title_width := _text_width(TITLE, TITLE_PIXEL_SCALE)
	var title_height := UiFont.pixel_height(TITLE_PIXEL_SCALE)
	_draw_text(
		TITLE,
		Vector2((size.x - title_width) * 0.5, (size.y - title_height) * 0.5),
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
		var label_height := UiFont.pixel_height(BUTTON_PIXEL_SCALE)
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
	UiFont.draw_top_left(self, text, origin, pixel_scale, color)
