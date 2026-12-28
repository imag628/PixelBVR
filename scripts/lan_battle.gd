extends Node

## LAN stage 2: host-authoritative two-aircraft flight sandbox.
## Host simulates its own PlayerFighter plus the remote client's EnemyFighter
## (EnemyAI disabled). Client uploads flight intents and renders snapshots.
## Weapons/countermeasures/damage are deliberately disabled in this stage.

const INPUT_INTERVAL := 1.0 / 30.0
const SNAPSHOT_INTERVAL := 1.0 / 30.0
const MANAGER_NAMES := [
	"MissileManager", "EnemyMissileManager", "CannonManager",
	"EnemyCannonManager", "ChaffField", "WeaponSelection",
]

var _player: Node2D
var _enemy: Node2D
var _particle_field: Node
var _touch_controls: Node
var _is_host: bool = false
var _input_accum: float = 0.0
var _snapshot_accum: float = 0.0
var _client_throttle_target: float = 90.0
var _client_afterburner: bool = false
var _was_throttle_up: bool = false


func _ready() -> void:
	process_physics_priority = -100
	_is_host = LanNetwork.is_host()
	var root := get_parent()
	var world := root.get_node_or_null("BattleView/BattleViewport/World")
	if world == null:
		return
	_player = world.get_node_or_null("PlayerFighter") as Node2D
	_enemy = world.get_node_or_null("EnemyFighter") as Node2D
	_particle_field = world.get_node_or_null("ParticleField")
	_touch_controls = root.get_node_or_null("TouchControls")
	if _touch_controls != null:
		_touch_controls.set("weapons_locked", true)
	for manager_name in MANAGER_NAMES:
		var manager := world.get_node_or_null(manager_name)
		if manager != null:
			manager.set_physics_process(false)
			manager.set_process_unhandled_input(false)
			manager.set_process(false)
	if _is_host:
		if _enemy != null:
			_enemy.call("set_ai_control", 0.0, 90.0, false)
			_enemy.set("ai_controlled", true)
	else:
		if _player != null:
			_player.set_physics_process(false)
		if _enemy != null:
			_enemy.set_physics_process(false)


func _physics_process(delta: float) -> void:
	if not LanNetwork.match_active() or _player == null or _enemy == null:
		return
	if _is_host:
		_apply_remote_input()
		_snapshot_accum += delta
		if _snapshot_accum >= SNAPSHOT_INTERVAL:
			_snapshot_accum = fmod(_snapshot_accum, SNAPSHOT_INTERVAL)
			LanNetwork.broadcast_battle_snapshot({
				"host": _capture_fighter(_player),
				"client": _capture_fighter(_enemy),
			})
	else:
		_apply_client_snapshot()
		_update_client_trails(delta)
		_update_client_intents()
		_input_accum += delta
		if _input_accum >= INPUT_INTERVAL:
			_input_accum = fmod(_input_accum, INPUT_INTERVAL)
			LanNetwork.send_battle_input({
				"steer": _client_steer_intent(),
				"throttle": _client_throttle_target,
				"afterburner": _client_afterburner,
			})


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
		"deep_stalled": bool(fighter.get("deep_stalled")),
		"deep_stall_time_remaining": float(fighter.get("deep_stall_time_remaining")),
		"in_boundary_zone": bool(fighter.get("in_boundary_zone")),
		"boundary_time_remaining": float(fighter.get("boundary_time_remaining")),
	}


func _apply_fighter_state(fighter: Node2D, state: Dictionary) -> void:
	if state.is_empty():
		return
	if state.has("position"):
		fighter.global_position = state["position"]
	fighter.rotation = float(state.get("rotation", fighter.rotation))
	fighter.set("speed_kmh", float(state.get("speed_kmh", fighter.get("speed_kmh"))))
	fighter.set("throttle_percent", float(state.get("throttle_percent", fighter.get("throttle_percent"))))
	fighter.set("afterburner", bool(state.get("afterburner", false)))
	fighter.set("current_g", float(state.get("current_g", 0.0)))
	fighter.set("alive", bool(state.get("alive", true)))
	fighter.set("radar_locked", bool(state.get("radar_locked", false)))
	fighter.set("target_in_cone", bool(state.get("target_in_cone", false)))
	fighter.set("state", int(state.get("state", 0)))
	fighter.set("deep_stalled", bool(state.get("deep_stalled", false)))
	fighter.set("deep_stall_time_remaining", float(state.get("deep_stall_time_remaining", 0.0)))
	fighter.set("in_boundary_zone", bool(state.get("in_boundary_zone", false)))
	fighter.set("boundary_time_remaining", float(state.get("boundary_time_remaining", 0.0)))


func _apply_client_snapshot() -> void:
	var snapshot := LanNetwork.battle_snapshot
	if snapshot.is_empty():
		return
	# Snapshot keys are host-perspective: client aircraft is our own player,
	# host aircraft is the local EnemyFighter used for the opponent view.
	_apply_fighter_state(_player, snapshot.get("client", {}))
	_apply_fighter_state(_enemy, snapshot.get("host", {}))


func _update_client_trails(delta: float) -> void:
	# Local visual-only particles follow the authoritative aircraft state.
	_player.call("_update_aircraft_trail", delta)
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
