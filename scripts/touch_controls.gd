extends Control

signal network_action(action: String)
signal pause_requested

## On-screen floating controls for Touch Mode (Settings → TOUCH MODE).
## Multi-touch router:
##   * one finger can hold a steering touch in the battle area (target heading);
##   * every other finger can independently press the floating buttons;
##   * touch indices are tracked per finger, so holding FIRE while steering or
##     holding THROTTLE + with another finger works simultaneously.
## Layout is anchored to the full screen (logical 2560×1440 canvas):
##   screen bottom-left: THROTTLE UP / THROTTLE DOWN (enlarged rounded buttons)
##   right of throttle: CHAFF / SWITCH / RELOAD stacked vertically
##   screen bottom-right: large circular FIRE
##   screen top-right: enlarged PAUSE button.
## All button fills are very transparent so the battlefield remains visible.
## Pressing a control dims it (fade) smoothly; releasing restores it. A steering
## touch shows a white ring pointer at the touch point, follows drags, and fades
## out over 1 second after release. In Touch Mode a desktop mouse left button
## uses the same floating buttons and steering pointer (hold button / drag in
## the battle area), while native multi-touch keeps working unchanged. These controls only exist while Touch Mode
## is ON and the player is alive; they hide when paused/dead and reset held
## states on exit/pause/death.

const WHITE := Color(0.96, 0.97, 0.99, 1.0)
## Almost-transparent fills: the battle background, dots and missiles show through.
const IDLE_FILL := Color(0.0, 0.0, 0.0, 0.08)
const IDLE_BORDER := Color(0.90, 0.93, 0.97, 0.86)
const PRESSED_FILL := Color(0.80, 0.87, 0.96, 0.20)
const PRESSED_BORDER := Color(1.0, 1.0, 1.0, 1.0)
const FIRE_RADIUS := 150.0
const TOUCH_TARGET_DEADZONE_PX := 24.0
const THROTTLE_SIZE := Vector2(220.0, 164.0)
const FUNCTION_SIZE := Vector2(256.0, 112.0)
const RADAR_BUTTON_SIZE := Vector2(132.0, 132.0)
const RADAR_BUTTON_GAP := 16.0
const RADAR_BUTTON_FIRE_GAP := 30.0
const PAUSE_SIZE := Vector2(216.0, 116.0)
const LAYOUT_LEFT_MARGIN := 40.0
const LAYOUT_BOTTOM_MARGIN := 64.0
const THROTTLE_GAP := 24.0
const FUNCTION_GAP := 16.0
const CLUSTER_GAP := 24.0
const FIRE_SCREEN_MARGIN := 64.0
const PAUSE_TOP_MARGIN := 56.0
const PAUSE_RIGHT_MARGIN := 56.0
## Shared PC / Android touch layout scale (the tuned Android size).
const ANDROID_LAYOUT_SCALE := 1.25
const PVP_LAYOUT_SCALE := 0.85
## Pressed controls fade to this opacity; release returns smoothly to 1.0.
const PRESSED_FADE_TARGET := 0.38
const PRESSED_FADE_SPEED := 6.0
const POINTER_RADIUS := 38.0
const POINTER_FADE_SECONDS := 1.0
## Synthetic indices for mouse input kept separate from real touch indices.
const MOUSE_BUTTON_INDEX := -1
const MOUSE_STEER_INDEX := -2

const BUTTON_IDS := ["throttle_up", "throttle_down", "chaff", "chaff_right", "switch_weapon", "reload", "fire", "pause"]

const GLYPHS := {
	"A": ["01110", "10001", "11111", "10001", "10001"],
	"C": ["01110", "10001", "10000", "10001", "01110"],
	"D": ["11110", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "11110", "10000", "11111"],
	"F": ["11111", "10000", "11110", "10000", "10000"],
	"H": ["10001", "10001", "11111", "10001", "10001"],
	"I": ["01110", "00100", "00100", "00100", "01110"],
	"L": ["10000", "10000", "10000", "10000", "11111"],
	"O": ["01110", "10001", "10001", "10001", "01110"],
	"R": ["11110", "10001", "11110", "10010", "10001"],
	"S": ["01111", "10000", "01110", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100"],
	"W": ["10001", "10001", "10101", "10101", "01010"],
}

var _player: Node2D
var _battle_view: Control
var _chaff_field: Node
var _weapon_selection: Node
var _cannon_manager: Node
var _pause_menu: Control
var _radar_system: Node
## touch index -> button id (only button touches; steering touch is separate)
var _touches: Dictionary = {}
var _steer_touch_index: int = -1
var _active: bool = false
## LAN client mode: weapon buttons are sent to the host instead of acting locally.
var network_input_mode: bool = false
## Local PvP P2: hold touch flags on this instance instead of the global
## TouchInputState used by the authority/P1 fighter.
var local_touch_state: bool = false
var local_throttle_up: bool = false
var local_throttle_down: bool = false
var local_fire_held: bool = false
## Shared-world PvP: a view shell has no local world nodes of its own. Set this
## before the node enters the tree to point steering/activity checks at P2 in
## the single shared battle world.
var player_override: Node2D = null
## Local PvP: only the left half shows the shared pause button.
var show_pause_button: bool = true
## Local PvP: emit pause_requested so the PvP root opens the shared overlay.
var external_pause_mode: bool = false
## Local PvP uses a more compact button set to leave more battlefield visible.
var pvp_compact_layout: bool = false
## per-button opacity multiplier, animated while pressed/released
var _button_fades: Dictionary = {}
## Steering touch pointers: dictionaries with position, alpha, fading.
var _pointers: Array[Dictionary] = []
var _steer_pointer: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var root := get_parent()
	if player_override != null and is_instance_valid(player_override):
		_player = player_override
	else:
		_player = root.get_node_or_null("BattleView/BattleViewport/World/PlayerFighter") as Node2D
	_battle_view = root.get_node_or_null("BattleView") as Control
	_chaff_field = root.get_node_or_null("BattleView/BattleViewport/World/ChaffField")
	_weapon_selection = root.get_node_or_null("BattleView/BattleViewport/World/WeaponSelection")
	_cannon_manager = root.get_node_or_null("BattleView/BattleViewport/World/CannonManager")
	_pause_menu = root.get_node_or_null("PauseMenu") as Control
	for button_id in BUTTON_IDS:
		_button_fades[button_id] = 1.0
	for button_id in ["radar_cycle", "radar_lock"]:
		_button_fades[button_id] = 1.0
	if local_touch_state:
		_reset_local_touch_state()
	else:
		TouchInputState.reset()
	_active = _is_active()
	visible = _active
	set_process(true)


func _exit_tree() -> void:
	if local_touch_state:
		_reset_local_touch_state()
	else:
		TouchInputState.reset()


func _reset_local_touch_state() -> void:
	local_throttle_up = false
	local_throttle_down = false
	local_fire_held = false


func _is_active() -> bool:
	if not GameSettings.touch_mode:
		return false
	if get_tree() == null or get_tree().paused:
		return false
	if _player == null or not bool(_player.get("alive")):
		return false
	# The shared-world P2 fighter is an EnemyFighter (ai_controlled=true) whose
	# steering/throttle is fed by PvpP2Input; this view's touch controls must
	# still remain active for that external player.
	if player_override == null and bool(_player.get("ai_controlled")):
		return false
	return true


func _process(delta: float) -> void:
	var now_active := _is_active()
	if now_active != _active:
		_active = now_active
		visible = _active
		if not _active:
			_release_all()
		queue_redraw()
	elif _active:
		_sync_mouse_holds()
		_animate_button_fades(delta)
		_animate_pointers(delta)
		queue_redraw()


## A dropped mouse-up must not leave a button dimmed/held forever. Input keeps
## the real button state independently of our synthetic touch bookkeeping.
func _sync_mouse_holds() -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	var changed := false
	if _touches.has(MOUSE_BUTTON_INDEX):
		_touches.erase(MOUSE_BUTTON_INDEX)
		changed = true
	if _steer_touch_index == MOUSE_STEER_INDEX:
		_steer_touch_index = -1
		_end_steer_pointer()
		changed = true
	if changed:
		_update_held_states()
		queue_redraw()


func _notification(what: int) -> void:
	# Losing focus/alt-tabbing can skip the release of a held touch or mouse.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if _active:
			_release_all()


func _animate_button_fades(delta: float) -> void:
	for button_id in _button_fades.keys():
		var target := PRESSED_FADE_TARGET if _is_button_held(button_id) else 1.0
		var current := float(_button_fades.get(button_id, 1.0))
		_button_fades[button_id] = move_toward(current, target, PRESSED_FADE_SPEED * delta)


func _animate_pointers(delta: float) -> void:
	for i in range(_pointers.size() - 1, -1, -1):
		var pointer: Dictionary = _pointers[i]
		if bool(pointer.get("fading", false)):
			pointer["alpha"] = float(pointer.get("alpha", 1.0)) - delta / POINTER_FADE_SECONDS
			if float(pointer["alpha"]) <= 0.0:
				_pointers.remove_at(i)
			else:
				_pointers[i] = pointer


func _release_all() -> void:
	_touches.clear()
	_steer_touch_index = -1
	_steer_pointer = {}
	_pointers.clear()
	for button_id in _button_fades.keys():
		_button_fades[button_id] = 1.0
	if local_touch_state:
		_reset_local_touch_state()
	else:
		TouchInputState.reset()
	queue_redraw()


func _battle_rect() -> Rect2:
	if _battle_view != null:
		return _battle_view.get_global_rect()
	return Rect2(0.0, 0.0, 2560.0, 1440.0)


func _screen_rect() -> Rect2:
	if size.x > 0.0 and size.y > 0.0:
		return Rect2(Vector2.ZERO, size)
	return get_viewport_rect()


func _layout_scale() -> float:
	if pvp_compact_layout:
		return PVP_LAYOUT_SCALE
	return ANDROID_LAYOUT_SCALE


func _fire_radius() -> float:
	return FIRE_RADIUS * _layout_scale()


func _pointer_radius() -> float:
	return POINTER_RADIUS * 1.5


func _fire_center() -> Vector2:
	var rect := _screen_rect()
	var radius := _fire_radius()
	return rect.end - Vector2(FIRE_SCREEN_MARGIN + radius, FIRE_SCREEN_MARGIN + radius)


func _button_rects() -> Dictionary:
	var rect := _screen_rect()
	var scale := _layout_scale()
	var throttle_size := THROTTLE_SIZE * scale
	var function_size := FUNCTION_SIZE * scale
	var pause_size := PAUSE_SIZE * scale
	var bottom := rect.end.y - LAYOUT_BOTTOM_MARGIN
	var left := rect.position.x + LAYOUT_LEFT_MARGIN
	var function_x := left + throttle_size.x + CLUSTER_GAP
	var rects := {
		"throttle_up": Rect2(left, bottom - throttle_size.y * 2.0 - THROTTLE_GAP, throttle_size.x, throttle_size.y),
		"throttle_down": Rect2(left, bottom - throttle_size.y, throttle_size.x, throttle_size.y),
		"chaff": Rect2(function_x, bottom - function_size.y * 3.0 - FUNCTION_GAP * 2.0, function_size.x, function_size.y),
		"switch_weapon": Rect2(function_x, bottom - function_size.y * 2.0 - FUNCTION_GAP, function_size.x, function_size.y),
		"reload": Rect2(function_x, bottom - function_size.y, function_size.x, function_size.y),
	}
	if show_pause_button:
		rects["pause"] = Rect2(rect.end.x - PAUSE_RIGHT_MARGIN - pause_size.x, rect.position.y + PAUSE_TOP_MARGIN, pause_size.x, pause_size.y)
	if _radar_buttons_enabled():
		# Debug RADAR TEST on Android/Android preview only: two near-square
		# touch buttons stacked vertically to the LEFT of the fire button.
		var radar_size := RADAR_BUTTON_SIZE * scale
		var radar_gap := RADAR_BUTTON_GAP * scale
		var fire_center := _fire_center()
		var stack_height := radar_size.y * 2.0 + radar_gap
		var radar_x := fire_center.x - _fire_radius() - RADAR_BUTTON_FIRE_GAP * scale - radar_size.x
		var radar_y := fire_center.y - stack_height * 0.5
		rects["radar_cycle"] = Rect2(radar_x, radar_y, radar_size.x, radar_size.y)
		rects["radar_lock"] = Rect2(radar_x, radar_y + radar_size.y + radar_gap, radar_size.x, radar_size.y)
	# Extra CHAFF directly above FIRE (shared by PC and Android).
	var fire := _fire_center()
	rects["chaff_right"] = Rect2(
		fire.x - function_size.x * 0.5,
		fire.y - _fire_radius() - 24.0 - function_size.y,
		function_size.x,
		function_size.y
	)
	return rects


func _button_at(canvas_position: Vector2) -> String:
	var rects := _button_rects()
	if canvas_position.distance_to(_fire_center()) <= _fire_radius():
		return "fire"
	for button_id in ["pause", "chaff_right", "chaff", "switch_weapon", "reload", "radar_cycle", "radar_lock", "throttle_up", "throttle_down"]:
		if rects.has(button_id) and (rects[button_id] as Rect2).has_point(canvas_position):
			return button_id
	return ""


func _radar_buttons_enabled() -> bool:
	# Shown whenever Touch Mode is on (PC or Android) and the player owns the
	# new radar (RADAR TEST, formal Classic/Quickstart, or 5v5). Touch Controls
	# itself handles the touch_mode on/off visibility.
	if _radar_system == null or not is_instance_valid(_radar_system):
		var root := get_parent()
		if root != null:
			_radar_system = root.get_node_or_null("BattleView/BattleViewport/World/RadarSystem")
			if _radar_system == null:
				# 5v5 uses a per-unit radar instead of the singleton name.
				var squad := root.get_node_or_null("SquadBattleController")
				if squad != null:
					_radar_system = squad.get("_player_radar")
	if _radar_system == null or not is_instance_valid(_radar_system):
		return false
	return bool(_radar_system.get("accept_input"))


## Used by MatchController's desktop mouse fallback: a click on a control must
## not also steer the aircraft. Returns false when Touch Controls are hidden.
func is_point_over_controls(canvas_position: Vector2) -> bool:
	return _is_active() and not _button_at(canvas_position).is_empty()


func is_point_over_steering_target(canvas_position: Vector2) -> bool:
	return _battle_rect().has_point(canvas_position) and _player_canvas_position().distance_to(canvas_position) >= TOUCH_TARGET_DEADZONE_PX


func _canvas_center() -> Vector2:
	var rect := _battle_rect()
	return rect.position + rect.size * 0.5


## The inertial camera lets the aircraft sit off-centre, so the steering origin
## is the aircraft's actual projected position (not the battle-area centre).
func _player_canvas_position() -> Vector2:
	var rect := _battle_rect()
	var fallback := rect.position + rect.size * 0.5
	if _player == null or _battle_view == null:
		return fallback
	var viewport := _battle_view.get_node_or_null("BattleViewport") as SubViewport
	if viewport == null:
		return fallback
	var player_view := viewport.get_canvas_transform() * _player.global_position
	return rect.position + (player_view / Vector2(viewport.size)) * rect.size


func _canvas_position(screen_position: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * screen_position


func _is_button_held(button_id: String) -> bool:
	return _touches.values().has(button_id)


func _update_held_states() -> void:
	if local_touch_state:
		local_throttle_up = _is_button_held("throttle_up")
		local_throttle_down = _is_button_held("throttle_down")
		local_fire_held = _is_button_held("fire")
	else:
		TouchInputState.throttle_up = _is_button_held("throttle_up")
		TouchInputState.throttle_down = _is_button_held("throttle_down")
		TouchInputState.fire_held = _is_button_held("fire")


func _input(event: InputEvent) -> void:
	if not _is_active():
		return
	if event is InputEventScreenTouch:
		var canvas_pos := _canvas_position(event.position)
		# Treat a cancelled touch as a release, not a repeated press.
		if event.pressed and not event.canceled:
			if _touches.has(event.index):
				return
			var button_id := _button_at(canvas_pos)
			if not button_id.is_empty():
				_press_button(event.index, button_id)
				get_viewport().set_input_as_handled()
				return
			if _steer_touch_index == -1 and _battle_rect().has_point(canvas_pos):
				_steer_touch_index = event.index
				_begin_steer_pointer(canvas_pos)
				_apply_steering(canvas_pos)
				get_viewport().set_input_as_handled()
		else:
			var handled := false
			if _touches.has(event.index):
				_touches.erase(event.index)
				_update_held_states()
				queue_redraw()
				handled = true
			if event.index == _steer_touch_index:
				_steer_touch_index = -1
				_end_steer_pointer()
				handled = true
			if handled:
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if _touches.has(event.index):
			get_viewport().set_input_as_handled()
			return
		if event.index == _steer_touch_index:
			var drag_pos := _canvas_position(event.position)
			_move_steer_pointer(drag_pos)
			_apply_steering(drag_pos)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		_input_mouse_button(event)
	elif event is InputEventMouseMotion:
		_input_mouse_motion(event)


func _input_mouse_button(event: InputEventMouseButton) -> void:
	# Godot's touch->mouse emulation uses device -1; ignore those duplicates so
	# a native finger is not handled twice as both ScreenTouch and mouse.
	if event.device < 0 or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var canvas_pos := _canvas_position(event.position)
	if event.pressed:
		if _touches.has(MOUSE_BUTTON_INDEX) or _steer_touch_index == MOUSE_STEER_INDEX:
			return
		var button_id := _button_at(canvas_pos)
		if not button_id.is_empty():
			_press_button(MOUSE_BUTTON_INDEX, button_id)
			get_viewport().set_input_as_handled()
			return
		if _steer_touch_index == -1 and _battle_rect().has_point(canvas_pos):
			_steer_touch_index = MOUSE_STEER_INDEX
			_begin_steer_pointer(canvas_pos)
			_apply_steering(canvas_pos)
			get_viewport().set_input_as_handled()
	else:
		var handled := false
		if _touches.has(MOUSE_BUTTON_INDEX):
			_touches.erase(MOUSE_BUTTON_INDEX)
			_update_held_states()
			queue_redraw()
			handled = true
		if _steer_touch_index == MOUSE_STEER_INDEX:
			_steer_touch_index = -1
			_end_steer_pointer()
			handled = true
		if handled:
			get_viewport().set_input_as_handled()


func _input_mouse_motion(event: InputEventMouseMotion) -> void:
	if event.device < 0:
		return
	if _touches.has(MOUSE_BUTTON_INDEX):
		get_viewport().set_input_as_handled()
		return
	if _steer_touch_index == MOUSE_STEER_INDEX:
		var drag_pos := _canvas_position(event.position)
		_move_steer_pointer(drag_pos)
		_apply_steering(drag_pos)
		get_viewport().set_input_as_handled()


func _begin_steer_pointer(canvas_pos: Vector2) -> void:
	var pointer := {"position": canvas_pos, "alpha": 1.0, "fading": false}
	_pointers.append(pointer)
	_steer_pointer = pointer


func _move_steer_pointer(canvas_pos: Vector2) -> void:
	if _steer_pointer.is_empty():
		return
	_steer_pointer["position"] = canvas_pos


func _end_steer_pointer() -> void:
	if _steer_pointer.is_empty():
		return
	_steer_pointer["fading"] = true
	_steer_pointer = {}


func _press_button(touch_index: int, button_id: String) -> void:
	var was_held := _is_button_held(button_id)
	# Only the newest touch owns a button. A missed release for an older touch
	# on the same control must not leave it dimmed/held forever.
	for existing_index in _touches.keys():
		if int(existing_index) != touch_index and str(_touches[existing_index]) == button_id:
			_touches.erase(existing_index)
	_touches[touch_index] = button_id
	_update_held_states()
	if was_held:
		queue_redraw()
		return
	if network_input_mode and button_id in ["chaff", "chaff_right", "switch_weapon", "reload"]:
		network_action.emit(button_id)
		queue_redraw()
		return
	match button_id:
		"chaff", "chaff_right":
			if _chaff_field != null and _chaff_field.has_method("try_deploy_player"):
				_chaff_field.call("try_deploy_player")
		"switch_weapon":
			if _weapon_selection != null and _weapon_selection.has_method("toggle_weapon"):
				_weapon_selection.call("toggle_weapon")
		"reload":
			if _cannon_manager != null and _cannon_manager.has_method("request_manual_reload"):
				_cannon_manager.call("request_manual_reload")
		"radar_cycle":
			if _radar_buttons_enabled() and _radar_system.has_method("cycle_cursor"):
				_radar_system.call("cycle_cursor")
		"radar_lock":
			if _radar_buttons_enabled() and _radar_system.has_method("toggle_lock"):
				_radar_system.call("toggle_lock")
		"pause":
			if external_pause_mode:
				pause_requested.emit()
			elif _pause_menu != null and _pause_menu.has_method("request_open_menu"):
				_pause_menu.call("request_open_menu")
	queue_redraw()


func _apply_steering(canvas_position: Vector2) -> bool:
	if _player == null:
		return false
	var rect := _battle_rect()
	if not rect.has_point(canvas_position):
		return false
	var viewport: SubViewport = null
	if _battle_view != null:
		viewport = _battle_view.get_node_or_null("BattleViewport") as SubViewport
	if viewport == null:
		return false
	var input_view := (canvas_position - rect.position) / rect.size * Vector2(viewport.size)
	var canvas_transform := viewport.get_canvas_transform()
	var player_view := canvas_transform * _player.global_position
	if input_view.distance_to(player_view) < TOUCH_TARGET_DEADZONE_PX:
		return false
	var world_point := canvas_transform.affine_inverse() * input_view
	var offset := world_point - _player.global_position
	if offset.length_squared() <= 0.000001:
		return false
	_player.call("set_touch_target_heading", offset.angle())
	return true


func _button_fade(button_id: String) -> float:
	return clampf(float(_button_fades.get(button_id, 1.0)), 0.0, 1.0)


func _button_style(pressed: bool, fade: float, corner_radius: int = 34) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	var fill := PRESSED_FILL if pressed else IDLE_FILL
	var border := PRESSED_BORDER if pressed else IDLE_BORDER
	style.bg_color = Color(fill.r, fill.g, fill.b, fill.a * fade)
	style.border_color = Color(border.r, border.g, border.b, border.a * fade)
	var scale := _layout_scale()
	var border_scale := 2.0
	style.set_border_width_all(maxi(1, int(round(4.0 * scale * border_scale))))
	style.set_corner_radius_all(maxi(1, int(round(float(corner_radius) * scale))))
	return style


func _draw() -> void:
	if not _active:
		return
	var rects := _button_rects()
	var scale := _layout_scale()
	for button_id in ["throttle_up", "throttle_down"]:
		var throttle_rect: Rect2 = rects[button_id]
		var throttle_fade := _button_fade(button_id)
		draw_style_box(_button_style(_is_button_held(button_id), throttle_fade, 40), throttle_rect)
	var button_ids: Array = ["chaff", "switch_weapon", "reload"]
	if show_pause_button:
		button_ids.append("pause")
	for button_id in button_ids:
		var rect: Rect2 = rects[button_id]
		var fade := _button_fade(button_id)
		draw_style_box(_button_style(_is_button_held(button_id), fade, 34), rect)
	for button_id in ["radar_cycle", "radar_lock"]:
		if not rects.has(button_id):
			continue
		var radar_rect: Rect2 = rects[button_id]
		draw_style_box(_button_style(_is_button_held(button_id), _button_fade(button_id), 34), radar_rect)
	if rects.has("radar_cycle"):
		_draw_centered_fitted_text("CYCLE", rects["radar_cycle"], 6.0 * scale, 4.0 * scale, _with_alpha(WHITE, _button_fade("radar_cycle")))
		_draw_centered_fitted_text("LOCK", rects["radar_lock"], 6.0 * scale, 4.0 * scale, _with_alpha(WHITE, _button_fade("radar_lock")))
	if rects.has("chaff_right"):
		draw_style_box(_button_style(_is_button_held("chaff_right"), _button_fade("chaff_right"), 34), rects["chaff_right"])
	_draw_throttle_arrow(rects["throttle_up"], true, _button_fade("throttle_up"))
	_draw_throttle_arrow(rects["throttle_down"], false, _button_fade("throttle_down"))
	_draw_centered_text("CHAFF", rects["chaff"], 6.0 * scale, _with_alpha(WHITE, _button_fade("chaff")))
	_draw_centered_text("WEAPON", rects["switch_weapon"], 6.0 * scale, _with_alpha(WHITE, _button_fade("switch_weapon")))
	_draw_centered_text("RELOAD", rects["reload"], 6.0 * scale, _with_alpha(WHITE, _button_fade("reload")))
	if rects.has("chaff_right"):
		_draw_centered_text("CHAFF", rects["chaff_right"], 6.0 * scale, _with_alpha(WHITE, _button_fade("chaff_right")))
	if show_pause_button:
		_draw_pause_icon(rects["pause"], _button_fade("pause"))
	# Large transparent circular FIRE button.
	var center := _fire_center()
	var radius := _fire_radius()
	var fire_pressed := _is_button_held("fire")
	var fire_fade := _button_fade("fire")
	var fire_fill := PRESSED_FILL if fire_pressed else IDLE_FILL
	var fire_border := PRESSED_BORDER if fire_pressed else IDLE_BORDER
	draw_circle(center, radius, Color(fire_fill.r, fire_fill.g, fire_fill.b, fire_fill.a * fire_fade))
	var border_scale := 2.0
	draw_arc(center, radius, 0.0, TAU, 128, Color(fire_border.r, fire_border.g, fire_border.b, fire_border.a * fire_fade), 5.0 * scale * border_scale, true)
	var fire_rect := Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0))
	_draw_centered_text("FIRE", fire_rect, 8.0 * scale, _with_alpha(WHITE, fire_fade))
	# White steering pointers: transparent interior; follow drags; fade on release.
	for pointer in _pointers:
		var alpha := clampf(float(pointer.get("alpha", 1.0)), 0.0, 1.0)
		if alpha <= 0.0:
			continue
		var pos: Vector2 = pointer.get("position", Vector2.ZERO)
		draw_arc(pos, _pointer_radius(), 0.0, TAU, 72, Color(1.0, 1.0, 1.0, alpha), 4.0 * _layout_scale(), true)


func _with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * clampf(alpha, 0.0, 1.0))


func _draw_throttle_arrow(rect: Rect2, up: bool, fade: float) -> void:
	var color := _with_alpha(WHITE, fade)
	var center := rect.position + rect.size * 0.5
	var scale := _layout_scale()
	if up:
		draw_colored_polygon(PackedVector2Array([
			Vector2(center.x, center.y - 40.0 * scale),
			Vector2(center.x - 40.0 * scale, center.y - 2.0 * scale),
			Vector2(center.x + 40.0 * scale, center.y - 2.0 * scale),
		]), color)
		draw_rect(Rect2(center.x - 12.0 * scale, center.y - 2.0 * scale, 24.0 * scale, 40.0 * scale), color)
	else:
		draw_colored_polygon(PackedVector2Array([
			Vector2(center.x, center.y + 40.0 * scale),
			Vector2(center.x - 40.0 * scale, center.y + 2.0 * scale),
			Vector2(center.x + 40.0 * scale, center.y + 2.0 * scale),
		]), color)
		draw_rect(Rect2(center.x - 12.0 * scale, center.y - 38.0 * scale, 24.0 * scale, 40.0 * scale), color)


func _draw_pause_icon(rect: Rect2, fade: float) -> void:
	var color := _with_alpha(WHITE, fade)
	var center := rect.position + rect.size * 0.5
	var scale := _layout_scale()
	draw_rect(Rect2(center.x - 27.0 * scale, center.y - 29.0 * scale, 18.0 * scale, 58.0 * scale), color)
	draw_rect(Rect2(center.x + 9.0 * scale, center.y - 29.0 * scale, 18.0 * scale, 58.0 * scale), color)


func _text_width(text: String, pixel_scale: float) -> float:
	return UiFont.text_width(text, pixel_scale)


func _draw_centered_text(text: String, rect: Rect2, pixel_scale: float, color: Color) -> void:
	var width := _text_width(text, pixel_scale)
	var height := UiFont.pixel_height(pixel_scale)
	var origin := rect.position + Vector2((rect.size.x - width) * 0.5, (rect.size.y - height) * 0.5)
	UiFont.draw_top_left(self, text, origin, pixel_scale, color)


func _draw_centered_fitted_text(text: String, rect: Rect2, desired_scale: float, min_scale: float, color: Color) -> void:
	# Shrink the text (not the button) until it fits inside a narrow square.
	var pixel_scale := desired_scale
	var max_width := maxf(rect.size.x - 20.0 * _layout_scale(), 1.0)
	while pixel_scale > min_scale and _text_width(text, pixel_scale) > max_width:
		pixel_scale -= 0.25
	_draw_centered_text(text, rect, pixel_scale, color)
