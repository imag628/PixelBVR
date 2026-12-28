extends Control

## Per-match setup for the formal 1v1 solo mode.
## Spawns each fighter on a vertical line: player at x=10 km, AI at the
## symmetric right-side line x=90 km. Their vertical separation is at most
## 50 km. Both aircraft face the map centre at spawn. New random spawns are
## generated on every battle scene load (new match / restart).
## Runs in _enter_tree so positions are set before EnemyFighter creates its AI
## controller and before any radar/tracker/HUD node becomes ready.

## Touch Mode steering: native screen touches are routed by TouchControls
## (which also owns the floating buttons and multi-touch indices). This root
## controller keeps a desktop mouse fallback: press/drag in the battle area
## sets a target heading from the vector (mouse − aircraft's actual screen
## position, via the SubViewport camera transform). The
## target persists after release so the aircraft can finish turning to it.
const TOUCH_TARGET_DEADZONE_PX := 24.0
const DEBUG_VIEW_SCRIPT := preload("res://scripts/debug_view_controller.gd")

@export var randomize_spawns: bool = true
## Local PvP owns its own PLAYER 1/2 WINS overlay; disable this single-player
## / LAN mission result controller for those battle instances.
@export var settlement_enabled: bool = true
@export var player_spawn_x_km: float = 10.0
@export var ai_spawn_x_km: float = 90.0
## Keep spawns outside the 4 km boundary-danger band; 8 km matches the
## previous formal spawn margin.
@export var vertical_margin_km: float = 8.0
@export var max_vertical_separation_km: float = 50.0
## 0 = fresh random seed each match; non-zero is useful for deterministic tests.
@export var spawn_seed: int = 0

var _player: Node2D
var _battle_view: Control
var _mouse_touch_held: bool = false
var _touch_controls: Control


func _enter_tree() -> void:
	var player := get_node_or_null("BattleView/BattleViewport/World/PlayerFighter") as Node2D
	var enemy := get_node_or_null("BattleView/BattleViewport/World/EnemyFighter") as Node2D
	if player == null or enemy == null:
		return
	if LanNetwork.match_active():
		# LAN stage 2: right-side fighter is the remote human, not AI. The
		# LanBattle node drives it from received client input on the host.
		enemy.set("ai_enabled", false)
	# Apply the per-battle aircraft selection before children become ready and
	# load their aircraft JSON (Quickstart randomizes each side; Solo uses the
	# player's selections). Official Solo selections use battle-only aliases so
	# they read the bundled canonical data without touching any local config file.
	GameConfig.clear_runtime_aircraft_aliases()
	var available := GameConfig.get_aircraft_ids()
	var player_id := str(GameConfig.selected_player_aircraft_id)
	var ai_id := str(GameConfig.selected_ai_aircraft_id)
	if GameConfig.selected_player_aircraft_official and not GameConfig.get_official_aircraft(player_id).is_empty():
		var player_alias := "__official_player__" + player_id
		GameConfig.register_runtime_aircraft_alias(player_alias, GameConfig.get_official_aircraft(player_id))
		player_id = player_alias
	elif not available.has(player_id):
		player_id = GameConfig.DEFAULT_AIRCRAFT_ID
	if GameConfig.selected_ai_aircraft_official and not GameConfig.get_official_aircraft(ai_id).is_empty():
		var ai_alias := "__official_ai__" + ai_id
		GameConfig.register_runtime_aircraft_alias(ai_alias, GameConfig.get_official_aircraft(ai_id))
		ai_id = ai_alias
	elif not available.has(ai_id):
		ai_id = GameConfig.DEFAULT_AIRCRAFT_ID
	player.set("aircraft_id", player_id)
	enemy.set("aircraft_id", ai_id)
	var player_cannon := get_node_or_null("BattleView/BattleViewport/World/CannonManager")
	if player_cannon != null:
		player_cannon.set("aircraft_id", player_id)
	# Both fighters use the same FlightController radar-lock interface; give each
	# one the other as its nose-radar target before any _ready/physics runs.
	player.call("set_radar_target", enemy)
	enemy.call("set_radar_target", player)
	if not randomize_spawns:
		return
	if LanNetwork.match_active() and spawn_seed == 0:
		spawn_seed = LanNetwork.match_seed
	var rng := RandomNumberGenerator.new()
	if spawn_seed == 0:
		rng.randomize()
	else:
		rng.seed = spawn_seed
	var min_y_km := clampf(vertical_margin_km, 0.0, GameUnits.MAP_SIZE_KM.y * 0.5)
	var max_y_km := GameUnits.MAP_SIZE_KM.y - min_y_km
	var y_player_km := rng.randf_range(min_y_km, max_y_km)
	var delta_km := clampf(max_vertical_separation_km, 0.0, GameUnits.MAP_SIZE_KM.y)
	var low_ai := maxf(min_y_km, y_player_km - delta_km)
	var high_ai := minf(max_y_km, y_player_km + delta_km)
	var y_ai_km := rng.randf_range(low_ai, high_ai)
	var player_pos := Vector2(
		GameUnits.km_to_world_pixels(player_spawn_x_km),
		GameUnits.km_to_world_pixels(y_player_km)
	)
	var enemy_pos := Vector2(
		GameUnits.km_to_world_pixels(ai_spawn_x_km),
		GameUnits.km_to_world_pixels(y_ai_km)
	)
	player.position = player_pos
	enemy.position = enemy_pos
	player.rotation = _rotation_facing_center(player_pos)
	enemy.rotation = _rotation_facing_center(enemy_pos)


func _ready() -> void:
	GameSettings.load_settings_if_needed()
	_player = get_node_or_null("BattleView/BattleViewport/World/PlayerFighter") as Node2D
	_battle_view = get_node_or_null("BattleView") as Control
	_touch_controls = get_node_or_null("TouchControls") as Control
	if LanNetwork.match_active():
		var lan_battle: Node = load("res://scripts/lan_battle.gd").new()
		lan_battle.name = "LanBattle"
		add_child(lan_battle)
	if settlement_enabled and not _is_ai_vs_ai_mode():
		var result_controller: Node = load("res://scripts/match_result_controller.gd").new()
		result_controller.name = "MatchResultController"
		add_child(result_controller)
	if _is_ai_vs_ai_mode():
		_attach_left_side_ai()
	if (
		GameSettings.debug_mode
		and not has_meta("pvp_shared_world")
		and _player != null
	):
		_setup_debug_view()


func _setup_debug_view() -> void:
	var world := get_node_or_null("BattleView/BattleViewport/World")
	if world == null:
		return
	var camera := world.get_node_or_null("Camera2D") as Camera2D
	var enemy := world.get_node_or_null("EnemyFighter") as Node2D
	if camera == null or enemy == null:
		return
	var controller := DEBUG_VIEW_SCRIPT.new()
	controller.name = "DebugViewController"
	add_child(controller)
	# One camera: own aircraft -> the other aircraft -> whole map -> own.
	controller.call("setup", [camera], [_player, enemy], [[0], [1], [-1]], ["本机", "敌机"])


func _is_ai_vs_ai_mode() -> bool:
	if GameConfig.ai_vs_ai_mode:
		return true
	for arg in OS.get_cmdline_args():
		if str(arg) == "--ai-vs-ai":
			return true
	for arg in OS.get_cmdline_user_args():
		if str(arg) == "--ai-vs-ai":
			return true
	return false


func _attach_left_side_ai() -> void:
	## Spectator/debug mode: attach the same EnemyAI script to the left fighter,
	## injecting that side's symmetric dependencies (player-owned managers and
	## "player" chaff owner). The right fighter keeps its EnemyFighter AI.
	if _player == null or not is_instance_valid(_player):
		return
	if not bool(_player.get("alive")):
		return
	_player.set("ai_difficulty_index", clampi(GameConfig.selected_player_ai_difficulty_index, 0, 3))
	var world := get_node_or_null("BattleView/BattleViewport/World")
	if world == null:
		return
	var options := {
		"own_missiles": world.get_node_or_null("MissileManager"),
		"incoming_missiles": world.get_node_or_null("EnemyMissileManager"),
		"own_cannon": world.get_node_or_null("CannonManager"),
		"chaff": world.get_node_or_null("ChaffField"),
		"chaff_owner": "player",
		"chaff_deploy_method": "try_deploy_player",
	}
	_player.call("attach_ai_controller", options, "PlayerAI")


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		# A finger/mouse may be released while the pause menu has input; drop
		# the active gesture but keep the already-set target heading.
		_mouse_touch_held = false


func _canvas_position(screen_position: Vector2) -> Vector2:
	# Match the pause menu's conversion: event positions may be in window
	# content space while the viewport uses the 2560x1440 logical canvas.
	return get_global_transform_with_canvas().affine_inverse() * screen_position


func _can_use_touch() -> bool:
	if not GameSettings.touch_mode:
		return false
	if _player == null or _battle_view == null:
		return false
	if get_tree().paused:
		return false
	if bool(_player.get("ai_controlled")):
		return false
	return bool(_player.get("alive"))


func _apply_touch_target(canvas_position: Vector2) -> bool:
	if _player == null or _battle_view == null:
		return false
	var rect := _battle_view.get_global_rect()
	if not rect.has_point(canvas_position):
		return false
	var viewport := _battle_view.get_node_or_null("BattleViewport") as SubViewport
	if viewport == null:
		return false
	# Steering is relative to the aircraft's ACTUAL projected position, not the
	# battle-area centre: the inertial camera lets the aircraft sit ahead of /
	# sideways from the camera centre. Map the pointer through the SubViewport
	# canvas transform back into world space for an exact heading.
	var view_size := Vector2(viewport.size)
	var input_view := (canvas_position - rect.position) / rect.size * view_size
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


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			_mouse_touch_held = false
			return
		if not _can_use_touch() or _mouse_touch_held:
			return
		var mouse_canvas := _canvas_position(event.position)
		if _battle_view == null or not _battle_view.get_global_rect().has_point(mouse_canvas):
			return
		if _touch_controls != null and bool(_touch_controls.call("is_point_over_controls", mouse_canvas)):
			return
		_mouse_touch_held = true
		_apply_touch_target(mouse_canvas)
	elif event is InputEventMouseMotion and _mouse_touch_held:
		if _can_use_touch():
			var motion_canvas := _canvas_position(event.position)
			if _touch_controls != null and bool(_touch_controls.call("is_point_over_controls", motion_canvas)):
				return
			_apply_touch_target(motion_canvas)


func _rotation_facing_center(from_position: Vector2) -> float:
	var direction := (GameUnits.MAP_CENTER - from_position)
	if direction.length_squared() <= 0.000001:
		return 0.0
	direction = direction.normalized()
	# FlightController forward at rotation r is Vector2.UP.rotated(r), whose
	# world angle is r - PI/2; therefore rotation = direction.angle() + PI/2.
	return direction.angle() + PI * 0.5
