extends Node

## LAN stage 3: host-authoritative weapons/damage with client weapon input and
## snapshot-driven projectile/cloud rendering. Host simulates both fighters
## (host player-side managers + remote client via enemy managers). Client
## predicts its own flight from the same input intent locally, while host keeps
## authority over death/damage; snapshots reconcile the predicted aircraft.

const INPUT_INTERVAL := 1.0 / 60.0
const SNAPSHOT_INTERVAL := 1.0 / 30.0
const CLIENT_SNAPSHOT_INTERVAL := SNAPSHOT_INTERVAL
const PREDICTION_SNAP_DISTANCE_WORLD := 24.0
const PREDICTION_SNAP_ANGLE_RAD := 0.13962634
const MANAGER_NAMES := [
	"MissileManager", "EnemyMissileManager", "CannonManager",
	"EnemyCannonManager", "ChaffField", "WeaponSelection",
]
const MISSILE_PROXY_SCRIPT := preload("res://scripts/lan_missile_proxy.gd")
const CLIENT_EFFECTS_SCRIPT := preload("res://scripts/lan_client_effects.gd")

var _player: Node2D
var _enemy: Node2D
var _world: Node
var _particle_field: Node
var _touch_controls: Node
var _missile_manager: Node
var _enemy_missile_manager: Node
var _cannon_manager: Node
var _enemy_cannon_manager: Node
var _chaff_field: Node
var _weapon_selection: Node
var _is_host: bool = false
var _input_accum: float = 0.0
var _snapshot_accum: float = 0.0
var _client_throttle_target: float = 90.0
var _client_afterburner: bool = false
var _was_throttle_up: bool = false
var _client_weapon_missile: bool = true
var _remote_weapon_missile: bool = true
var _missile_proxies: Dictionary = {}
var _client_effect_layer: Node2D
## Client-side interpolation: no local flight simulation is changed. The newest
## host snapshot is blended from the previous one over one snapshot interval,
## so 30Hz authority is rendered smoothly at 60Hz physics.
var _client_snapshot_source: Dictionary = {}
var _client_snapshot_prev: Dictionary = {}
var _client_snapshot_curr: Dictionary = {}
var _client_snapshot_age: float = 0.0
var _client_prediction_initialized: bool = false


func _ready() -> void:
	process_physics_priority = -100
	_is_host = LanNetwork.is_host()
	var root := get_parent()
	_world = root.get_node_or_null("BattleView/BattleViewport/World")
	if _world == null:
		return
	_player = _world.get_node_or_null("PlayerFighter") as Node2D
	_enemy = _world.get_node_or_null("EnemyFighter") as Node2D
	_particle_field = _world.get_node_or_null("ParticleField")
	_touch_controls = root.get_node_or_null("TouchControls")
	_missile_manager = _world.get_node_or_null("MissileManager")
	_enemy_missile_manager = _world.get_node_or_null("EnemyMissileManager")
	_cannon_manager = _world.get_node_or_null("CannonManager")
	_enemy_cannon_manager = _world.get_node_or_null("EnemyCannonManager")
	_chaff_field = _world.get_node_or_null("ChaffField")
	_weapon_selection = _world.get_node_or_null("WeaponSelection")
	if _is_host:
		if _enemy != null:
			_enemy.call("set_ai_control", 0.0, 90.0, false)
			_enemy.set("ai_controlled", true)
		return
	if _touch_controls != null:
		_touch_controls.set("network_input_mode", true)
		_touch_controls.connect("network_action", Callable(self, "_on_client_network_action"))
	for manager_name in MANAGER_NAMES:
		var manager := _world.get_node_or_null(manager_name)
		if manager != null:
			manager.set_physics_process(false)
			manager.set_process_unhandled_input(false)
			manager.set_process(false)
	if _player != null:
		# Client prediction uses the same FlightController integration as the
		# host's remote aircraft, but never runs authoritative death/radar gates.
		_player.set("network_prediction_enabled", true)
		_player.set("ai_controlled", true)
		_player.set("debug_loadout_hotkeys", false)
		_player.set_physics_process(true)
	if _enemy != null:
		_enemy.set_physics_process(false)
	if _weapon_selection != null:
		_weapon_selection.set("selected_weapon", 0)
	_client_effect_layer = CLIENT_EFFECTS_SCRIPT.new()
	_client_effect_layer.name = "LanClientEffects"
	_world.add_child(_client_effect_layer)


func _physics_process(delta: float) -> void:
	if not LanNetwork.match_active() or _player == null or _enemy == null:
		return
	if _is_host:
		_consume_remote_actions()
		_apply_remote_input()
		_snapshot_accum += delta
		if _snapshot_accum >= SNAPSHOT_INTERVAL:
			_snapshot_accum = fmod(_snapshot_accum, SNAPSHOT_INTERVAL)
			LanNetwork.broadcast_battle_snapshot(_build_snapshot())
	else:
		_handle_client_keyboard_actions()
		_update_client_view(delta)
		_update_remote_trail(delta)
		_update_client_intents()
		if _player != null:
			_player.call("set_ai_control", _client_steer_intent(), _client_throttle_target, _client_afterburner)
		_input_accum += delta
		if _input_accum >= INPUT_INTERVAL:
			_input_accum = fmod(_input_accum, INPUT_INTERVAL)
			LanNetwork.send_battle_input({
				"steer": _client_steer_intent(),
				"throttle": _client_throttle_target,
				"afterburner": _client_afterburner,
				"fire": Input.is_action_pressed("fire") or TouchInputState.fire_held,
			})


func _consume_remote_actions() -> void:
	for action in LanNetwork.take_remote_actions():
		match str(action):
			"switch_weapon":
				_remote_weapon_missile = not _remote_weapon_missile
			"chaff":
				if _chaff_field != null:
					_chaff_field.call("try_deploy_ai")
			"reload":
				if _enemy_cannon_manager != null and _enemy_cannon_manager.has_method("request_manual_reload"):
					_enemy_cannon_manager.call("request_manual_reload")


func _apply_remote_input() -> void:
	var input := LanNetwork.remote_input
	if input.is_empty():
		return
	_enemy.call(
		"set_ai_control",
		float(input.get("steer", 0.0)),
		float(input.get("throttle", 90.0)),
		bool(input.get("afterburner", false))
	)
	var fire := bool(input.get("fire", false))
	if _remote_weapon_missile:
		if _enemy_cannon_manager != null:
			_enemy_cannon_manager.call("set_ai_fire_requested", false)
		if fire and _enemy_missile_manager != null:
			_enemy_missile_manager.call("try_fire_ai")
	else:
		if _enemy_cannon_manager != null:
			_enemy_cannon_manager.call("set_ai_fire_requested", fire)


func _build_snapshot() -> Dictionary:
	var cannon_host := _host_cannon_state(_cannon_manager)
	var cannon_client := _host_cannon_state(_enemy_cannon_manager)
	var chaff_clouds: Array = []
	if _chaff_field != null and _chaff_field.has_method("get_clouds"):
		chaff_clouds = _chaff_field.call("get_clouds").duplicate(true)
	return {
		"host": _capture_fighter(_player),
		"client": _capture_fighter(_enemy),
		"missiles": _capture_missiles(),
		"bullets": _capture_bullets(),
		"chaff_clouds": chaff_clouds,
		"chaff_remaining": {
			"host": int(_chaff_field.call("get_remaining_charges", "player")) if _chaff_field != null else 0,
			"client": int(_chaff_field.call("get_remaining_charges", "ai")) if _chaff_field != null else 0,
		},
		"host_cannon": cannon_host,
		"client_cannon": cannon_client,
	}


func _host_cannon_state(manager: Node) -> Dictionary:
	if manager == null:
		return {}
	if manager.has_method("get_cannon_state"):
		return manager.call("get_cannon_state")
	return {
		"ammo": int(manager.get("ammo")),
		"max_ammo": int(manager.get("max_ammo")),
		"heat": float(manager.get("heat")),
		"heat_capacity": float(manager.get("heat_capacity")),
		"reload_remaining": float(manager.get("reload_remaining")),
		"reloading": bool(manager.call("is_reloading")),
		"bullet_count": int(manager.call("get_bullet_count")),
	}


func _capture_fighter(fighter: Node2D) -> Dictionary:
	return {
		"position": fighter.global_position,
		"rotation": fighter.rotation,
		"speed_kmh": float(fighter.get("speed_kmh")),
		"throttle_percent": float(fighter.get("throttle_percent")),
		"afterburner": bool(fighter.get("afterburner")),
		"current_g": float(fighter.get("current_g")),
		"alive": bool(fighter.get("alive")),
		"radar_locked": bool(fighter.get("radar_locked")),
		"target_in_cone": bool(fighter.get("target_in_cone")),
		"state": int(fighter.get("state")),
		"missile_count": int(fighter.get("missile_count")),
		"max_missile_count": int(fighter.get("max_missile_count")),
		"deep_stalled": bool(fighter.get("deep_stalled")),
		"deep_stall_time_remaining": float(fighter.get("deep_stall_time_remaining")),
		"in_boundary_zone": bool(fighter.get("in_boundary_zone")),
		"boundary_time_remaining": float(fighter.get("boundary_time_remaining")),
	}


func _capture_missiles() -> Array:
	var out: Array = []
	if _missile_manager != null and _missile_manager.has_method("get_alive_missiles"):
		for missile in _missile_manager.call("get_alive_missiles"):
			_append_missile_snapshot(out, missile, "host")
	if _enemy_missile_manager != null and _enemy_missile_manager.has_method("get_alive_missiles"):
		for missile in _enemy_missile_manager.call("get_alive_missiles"):
			_append_missile_snapshot(out, missile, "client")
	return out


func _append_missile_snapshot(out: Array, missile: Node2D, owner_side: String) -> void:
	if not is_instance_valid(missile):
		return
	out.append({
		"id": int(missile.get_instance_id()),
		"owner": owner_side,
		"position": missile.global_position,
		"rotation": missile.rotation,
		"powered": float(missile.get("age")) < float(missile.get("power_seconds")),
		"active_radar": bool(missile.call("is_active_radar_threat")),
	})


func _capture_bullets() -> Array:
	var out: Array = []
	if _cannon_manager != null:
		for bullet in _cannon_manager.get("_bullets"):
			out.append({"owner": "host", "position": bullet["position"], "velocity": bullet["velocity"]})
	if _enemy_cannon_manager != null:
		for bullet in _enemy_cannon_manager.get("_bullets"):
			out.append({"owner": "client", "position": bullet["position"], "velocity": bullet["velocity"]})
	return out


func _apply_fighter_state(fighter: Node2D, state: Dictionary) -> void:
	if state.is_empty():
		return
	if not bool(fighter.get("alive")):
		return
	if not bool(state.get("alive", true)):
		fighter.call("destroy_aircraft")
		return
	if state.has("position"):
		fighter.global_position = state["position"]
	fighter.rotation = float(state.get("rotation", fighter.rotation))
	fighter.set("speed_kmh", float(state.get("speed_kmh", fighter.get("speed_kmh"))))
	fighter.set("throttle_percent", float(state.get("throttle_percent", fighter.get("throttle_percent"))))
	fighter.set("afterburner", bool(state.get("afterburner", false)))
	fighter.set("current_g", float(state.get("current_g", 0.0)))
	fighter.set("radar_locked", bool(state.get("radar_locked", false)))
	fighter.set("target_in_cone", bool(state.get("target_in_cone", false)))
	fighter.set("state", int(state.get("state", 0)))
	fighter.set("missile_count", int(state.get("missile_count", fighter.get("missile_count"))))
	fighter.set("max_missile_count", int(state.get("max_missile_count", fighter.get("max_missile_count"))))
	fighter.set("deep_stalled", bool(state.get("deep_stalled", false)))
	fighter.set("deep_stall_time_remaining", float(state.get("deep_stall_time_remaining", 0.0)))
	fighter.set("in_boundary_zone", bool(state.get("in_boundary_zone", false)))
	fighter.set("boundary_time_remaining", float(state.get("boundary_time_remaining", 0.0)))


func _update_client_view(delta: float) -> void:
	var raw := LanNetwork.battle_snapshot
	if raw.is_empty():
		return
	var new_snapshot := false
	if not is_same(raw, _client_snapshot_source):
		_client_snapshot_source = raw
		_client_snapshot_prev = _client_snapshot_curr
		_client_snapshot_curr = raw
		if _client_snapshot_prev.is_empty():
			_client_snapshot_prev = raw
		_client_snapshot_age = 0.0
		new_snapshot = true
	var alpha := clampf(_client_snapshot_age / maxf(CLIENT_SNAPSHOT_INTERVAL, 0.001), 0.0, 1.0)
	_apply_client_snapshot_at(alpha, new_snapshot)
	_client_snapshot_age = minf(_client_snapshot_age + delta, CLIENT_SNAPSHOT_INTERVAL)


func _apply_client_snapshot_at(alpha: float, new_snapshot: bool) -> void:
	var prev := _client_snapshot_prev
	var curr := _client_snapshot_curr
	if curr.is_empty():
		return
	_apply_fighter_state(_enemy, _interpolate_fighter_state(prev.get("host", {}), curr.get("host", {}), alpha))
	_apply_client_missiles(_interpolate_missiles(prev.get("missiles", []), curr.get("missiles", []), alpha))
	if new_snapshot:
		# Discrete state and freshly spawned effects arrive with a new snapshot.
		# Bullets are redrawn every frame from their snapshot velocity.
		_reconcile_predicted_client(curr.get("client", {}))
		_apply_client_weapon_state(curr)
		if _client_effect_layer != null:
			_client_effect_layer.call("set_bullets", curr.get("bullets", []))
		_apply_client_chaff(curr)


func _reconcile_predicted_client(authority: Dictionary) -> void:
	if _player == null or authority.is_empty():
		return
	if not bool(_player.get("alive")):
		return
	if not bool(authority.get("alive", true)):
		_player.call("destroy_aircraft")
		return
	# Non-flight state is always authoritative, even when prediction is kept.
	for key in [
		"state", "radar_locked", "target_in_cone", "missile_count", "max_missile_count",
		"deep_stalled", "deep_stall_time_remaining", "in_boundary_zone", "boundary_time_remaining",
	]:
		if authority.has(key):
			_player.set(key, authority[key])
	if not _client_prediction_initialized:
		_apply_fighter_state(_player, authority)
		_client_prediction_initialized = true
		return
	var auth_pos: Vector2 = authority.get("position", _player.global_position)
	var auth_rot := float(authority.get("rotation", _player.rotation))
	var position_error: float = _player.global_position.distance_to(auth_pos)
	var angle_error := absf(wrapf(auth_rot - float(_player.rotation), -PI, PI))
	# Do not pull the predicted plane back to every delayed snapshot: the host
	# state naturally trails the client by the network RTT. Only real drift
	# (lost input or unexpected divergence) snaps to the host state.
	if position_error > PREDICTION_SNAP_DISTANCE_WORLD or angle_error > PREDICTION_SNAP_ANGLE_RAD:
		_apply_fighter_state(_player, authority)


func _interpolate_fighter_state(previous: Dictionary, current: Dictionary, alpha: float) -> Dictionary:
	if previous.is_empty() or current.is_empty():
		return current
	if not bool(previous.get("alive", true)) or not bool(current.get("alive", true)):
		return current
	var out := current.duplicate(false)
	var from_pos: Vector2 = previous.get("position", current.get("position", Vector2.ZERO))
	var to_pos: Vector2 = current.get("position", from_pos)
	out["position"] = from_pos.lerp(to_pos, alpha)
	out["rotation"] = lerp_angle(
		float(previous.get("rotation", current.get("rotation", 0.0))),
		float(current.get("rotation", 0.0)),
		alpha
	)
	for key in ["speed_kmh", "throttle_percent", "current_g"]:
		out[key] = lerpf(
			float(previous.get(key, current.get(key, 0.0))),
			float(current.get(key, 0.0)),
			alpha
		)
	return out


func _interpolate_missiles(previous: Array, current: Array, alpha: float) -> Array:
	var prev_by_id := {}
	for raw_prev in previous:
		if raw_prev is Dictionary:
			prev_by_id[int(raw_prev.get("id", 0))] = raw_prev
	var out: Array = []
	for raw_curr in current:
		if not (raw_curr is Dictionary):
			continue
		var data: Dictionary = raw_curr.duplicate(false)
		var prev: Dictionary = prev_by_id.get(int(data.get("id", 0)), {})
		if not prev.is_empty():
			var from_pos: Vector2 = prev.get("position", data.get("position", Vector2.ZERO))
			var to_pos: Vector2 = data.get("position", from_pos)
			data["position"] = from_pos.lerp(to_pos, alpha)
			data["rotation"] = lerp_angle(
				float(prev.get("rotation", data.get("rotation", 0.0))),
				float(data.get("rotation", 0.0)),
				alpha
			)
		out.append(data)
	return out


func _apply_client_weapon_state(snapshot: Dictionary) -> void:
	if _weapon_selection != null:
		_weapon_selection.set("selected_weapon", 0 if _client_weapon_missile else 1)
	var cannon_state: Dictionary = snapshot.get("client_cannon", {})
	if _cannon_manager != null and not cannon_state.is_empty():
		_cannon_manager.set("ammo", int(cannon_state.get("ammo", _cannon_manager.get("ammo"))))
		_cannon_manager.set("max_ammo", int(cannon_state.get("max_ammo", _cannon_manager.get("max_ammo"))))
		_cannon_manager.set("heat", float(cannon_state.get("heat", 0.0)))
		_cannon_manager.set("heat_capacity", float(cannon_state.get("heat_capacity", _cannon_manager.get("heat_capacity"))))
		_cannon_manager.set("reload_remaining", float(cannon_state.get("reload_remaining", 0.0)))


func _apply_client_chaff(snapshot: Dictionary) -> void:
	if _chaff_field == null:
		return
	var remaining: Dictionary = snapshot.get("chaff_remaining", {})
	if remaining.has("client"):
		var remaining_map: Dictionary = _chaff_field.get("_remaining")
		remaining_map["player"] = int(remaining["client"])
	var typed_clouds: Array[Dictionary] = []
	for cloud in snapshot.get("chaff_clouds", []):
		if cloud is Dictionary:
			typed_clouds.append(cloud)
	_chaff_field.set("_clouds", typed_clouds)
	_chaff_field.queue_redraw()


func _apply_client_missiles(list: Array) -> void:
	var seen := {}
	for data in list:
		if not (data is Dictionary):
			continue
		var id := int(data.get("id", 0))
		if id == 0:
			continue
		seen[id] = true
		var proxy: Node2D = _missile_proxies.get(id)
		if proxy == null or not is_instance_valid(proxy):
			proxy = MISSILE_PROXY_SCRIPT.new()
			proxy.name = "LanMissile_%d" % id
			proxy.set("owner_side", str(data.get("owner", "host")))
			_world.add_child(proxy)
			_missile_proxies[id] = proxy
		proxy.call(
			"apply_snapshot",
			data.get("position", Vector2.ZERO),
			float(data.get("rotation", 0.0)),
			bool(data.get("powered", false)),
			bool(data.get("active_radar", false))
		)
	for id in _missile_proxies.keys():
		if not seen.has(id):
			var old: Node2D = _missile_proxies[id]
			if is_instance_valid(old):
				old.queue_free()
			_missile_proxies.erase(id)
	var incoming: Array[Node2D] = []
	var friendly: Array[Node2D] = []
	for id in _missile_proxies.keys():
		var proxy: Node2D = _missile_proxies[id]
		if not is_instance_valid(proxy):
			continue
		if str(proxy.get("owner_side")) == "host":
			incoming.append(proxy)
		else:
			friendly.append(proxy)
	if _enemy_missile_manager != null:
		_enemy_missile_manager.set("_missiles", incoming)
	if _missile_manager != null:
		_missile_manager.set("_missiles", friendly)


func _handle_client_keyboard_actions() -> void:
	if Input.is_action_just_pressed("switch_weapon"):
		_request_client_action("switch_weapon")
	if Input.is_action_just_pressed("chaff"):
		_request_client_action("chaff")
	if Input.is_action_just_pressed("reload"):
		_request_client_action("reload")


func _on_client_network_action(action: String) -> void:
	if _is_host:
		return
	var normalized := "chaff" if action == "chaff_right" else action
	_request_client_action(normalized)


func _request_client_action(action: String) -> void:
	if action == "switch_weapon":
		_client_weapon_missile = not _client_weapon_missile
		if _weapon_selection != null and _weapon_selection.has_method("toggle_weapon"):
			_weapon_selection.call("toggle_weapon")
		LanNetwork.send_battle_action("switch_weapon")
	elif action == "chaff":
		LanNetwork.send_battle_action("chaff")
	elif action == "reload":
		LanNetwork.send_battle_action("reload")


func _update_remote_trail(delta: float) -> void:
	# The predicted local player emits its own trail from FlightController now.
	_enemy.call("_update_aircraft_trail", delta)


func _update_client_intents() -> void:
	var up := Input.is_action_pressed("move_up") or TouchInputState.throttle_up
	var down := Input.is_action_pressed("move_down") or TouchInputState.throttle_down
	var up_just_pressed := up and not _was_throttle_up
	if _client_afterburner:
		if down:
			_client_afterburner = false
			_client_throttle_target = 100.0
	else:
		if up_just_pressed and not down and _client_throttle_target >= 100.0:
			_client_afterburner = true
			_client_throttle_target = 100.0
		elif up and not down:
			_client_throttle_target = 100.0
		elif down and not up:
			_client_throttle_target = 0.0
	_was_throttle_up = up


func _client_steer_intent() -> float:
	var left := Input.is_action_pressed("move_left")
	var right := Input.is_action_pressed("move_right")
	if left or right:
		_player.set("touch_heading_active", false)
	if right and not left:
		return 1.0
	if left and not right:
		return -1.0
	if bool(_player.get("touch_heading_active")):
		var current_heading: float = float(_player.get("rotation")) - PI * 0.5
		var heading_error := wrapf(float(_player.get("touch_target_heading_rad")) - current_heading, -PI, PI)
		var deadband := deg_to_rad(float(_player.get("touch_heading_deadband_deg")))
		if absf(heading_error) <= deadband:
			return 0.0
		return clampf(heading_error / deg_to_rad(maxf(float(_player.get("touch_full_turn_error_deg")), 1.0)), -1.0, 1.0)
	return 0.0
