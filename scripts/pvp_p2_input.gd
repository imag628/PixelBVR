extends Node

## Local PvP: translates P2 keyboard/touch input directly onto the shared
## world's second fighter (the EnemyFighter node + EnemyMissileManager /
## EnemyCannonManager). There is no second battle world and no snapshot mirror.
## All effects (flight, missiles, cannon, chaff) happen in the same simulation
## as P1.

var _p2: Node2D
var _p2_missiles: Node
var _p2_cannon: Node
var _p2_chaff: Node
var _p2_weapon_state: Node
var _p2_touch: Control
var _p2_keys: Dictionary = {}

var _weapon_missile: bool = true
var _prev_action_down: Dictionary = {}
var _throttle_target: float = 90.0
var _afterburner: bool = false
var _was_throttle_up: bool = false


func setup(p2: Node2D, missiles: Node, cannon: Node, chaff: Node, weapon_state: Node, touch: Control) -> void:
	_p2 = p2
	_p2_missiles = missiles
	_p2_cannon = cannon
	_p2_chaff = chaff
	_p2_weapon_state = weapon_state
	_p2_touch = touch
	_p2_keys = PvpConfig.bindings_for(1)
	for action in ["switch_weapon", "chaff", "reload"]:
		_prev_action_down[action] = false
	if _p2_weapon_state != null and _p2_weapon_state.has_method("toggle_weapon"):
		# Both selectors start on the missile.
		_weapon_missile = bool(_p2_weapon_state.call("is_missile_selected"))
	process_physics_priority = -100


func _ready() -> void:
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	if get_tree() == null or get_tree().paused:
		return
	if _p2 == null or not is_instance_valid(_p2) or not bool(_p2.get("alive")):
		_request_cannon(false)
		return
	_poll_keyboard_actions()
	_apply_flight_and_fire()


func _on_touch_action(action: String) -> void:
	_perform_action(action)


func _poll_keyboard_actions() -> void:
	for action in ["switch_weapon", "chaff", "reload"]:
		var down := _key_down(action)
		if down and not bool(_prev_action_down.get(action, false)):
			_perform_action(action)
		_prev_action_down[action] = down


func _perform_action(action: String) -> void:
	match action:
		"switch_weapon":
			if _p2_weapon_state != null and _p2_weapon_state.has_method("toggle_weapon"):
				_p2_weapon_state.call("toggle_weapon")
				_weapon_missile = not _weapon_missile
		"chaff", "chaff_right":
			if _p2_chaff != null and _p2_chaff.has_method("try_deploy_ai"):
				_p2_chaff.call("try_deploy_ai")
		"reload":
			if _p2_cannon != null and _p2_cannon.has_method("request_manual_reload"):
				_p2_cannon.call("request_manual_reload")


func _apply_flight_and_fire() -> void:
	var up := _key_down("move_up") or _touch_bool("local_throttle_up")
	var down := _key_down("move_down") or _touch_bool("local_throttle_down")
	var up_just_pressed := up and not _was_throttle_up
	if _afterburner:
		if down:
			_afterburner = false
			_throttle_target = 100.0
	else:
		if up_just_pressed and not down and _throttle_target >= 100.0:
			_afterburner = true
			_throttle_target = 100.0
		elif up and not down:
			_throttle_target = 100.0
		elif down and not up:
			_throttle_target = 0.0
	_was_throttle_up = up
	_p2.call("set_ai_control", _steer_intent(), _throttle_target, _afterburner)
	var fire := _key_down("fire") or _touch_bool("local_fire_held")
	if _weapon_missile:
		_request_cannon(false)
		if fire and _p2_missiles != null and _p2_missiles.has_method("try_fire_ai"):
			_p2_missiles.call("try_fire_ai")
	else:
		_request_cannon(fire)


func _steer_intent() -> float:
	var left := _key_down("move_left")
	var right := _key_down("move_right")
	if left or right:
		_p2.set("touch_heading_active", false)
	if right and not left:
		return 1.0
	if left and not right:
		return -1.0
	if bool(_p2.get("touch_heading_active")):
		var current_heading: float = float(_p2.get("rotation")) - PI * 0.5
		var heading_error := wrapf(float(_p2.get("touch_target_heading_rad")) - current_heading, -PI, PI)
		var deadband := deg_to_rad(float(_p2.get("touch_heading_deadband_deg")))
		if absf(heading_error) <= deadband:
			return 0.0
		return clampf(
			heading_error / deg_to_rad(maxf(float(_p2.get("touch_full_turn_error_deg")), 1.0)),
			-1.0,
			1.0
		)
	return 0.0


func _request_cannon(on: bool) -> void:
	if _p2_cannon != null and is_instance_valid(_p2_cannon) and _p2_cannon.has_method("set_ai_fire_requested"):
		_p2_cannon.call("set_ai_fire_requested", on)


func _key_down(action: String) -> bool:
	if not _p2_keys.has(action):
		return false
	return Input.is_key_pressed(int(_p2_keys[action]))


func _touch_bool(property: String) -> bool:
	return _p2_touch != null and is_instance_valid(_p2_touch) and bool(_p2_touch.get(property))
