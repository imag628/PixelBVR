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
const RADAR_SYSTEM_SCRIPT := preload("res://scripts/radar_system.gd")
const RADAR_MARKS_SCRIPT := preload("res://scripts/radar_marks_world.gd")
const RADAR_READOUT_SCRIPT := preload("res://scripts/radar_readout_hud.gd")
const RADAR_RWR_SCRIPT := preload("res://scripts/radar_rwr_hud.gd")
## Debug -> RADAR TEST fixed layout (world kilometres, accepted by the user).
const RADAR_TEST_PLAYER_KM := Vector2(20.0, 50.0)
const RADAR_TEST_ENEMY_KM: Array[Vector2] = [
	Vector2(50.0, 32.0), Vector2(56.0, 50.0), Vector2(46.0, 68.0),
]
const RADAR_TEST_CRUISE_KMH := 700.0
## 5 VS 5 formation: five aircraft per team, vertical spacing 12 km, team
## centre random in 32..68 km (keeps the ±24 km wing rows inside 8..92 km).
const FIVE_TEAM_CENTER_MIN_KM := 32.0
const FIVE_TEAM_CENTER_MAX_KM := 68.0
const FIVE_ROW_OFFSETS_KM: Array[float] = [-24.0, -12.0, 0.0, 12.0, 24.0]
const FIVE_BLUE_WING_OFFSETS_KM: Array[float] = [-24.0, -12.0, 12.0, 24.0]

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
var _extra_enemies: Array[Node2D] = []
var _new_radar_system: Node
var _enemy_radar_systems: Array[Node] = []
var _five_roster_blue_ids: Array = []
var _five_roster_red_ids: Array = []
var _five_ai_difficulties: Array[int] = []
var _five_y_center_km: float = 50.0


func _enter_tree() -> void:
	var player := get_node_or_null("BattleView/BattleViewport/World/PlayerFighter") as Node2D
	var enemy := get_node_or_null("BattleView/BattleViewport/World/EnemyFighter") as Node2D
	if player == null or enemy == null:
		return
	if bool(GameConfig.five_v_five_mode):
		_prepare_five_v_five_battle(player, enemy)
		return
	# The legacy/AI-vs-AI/radar-test/LAN/PvP paths are not Classic 1v1.
	# Clear the promoted new-Classic flag explicitly even if the scene is
	# launched directly (bypassing the menu).
	if _is_ai_vs_ai_mode() or _is_radar_test_mode() or LanNetwork.match_active() or has_meta("pvp_shared_world"):
		GameConfig.new_mechanics_classic_mode = false
	if LanNetwork.match_active():
		# LAN stage 2: right-side fighter is the remote human, not AI. The
		# LanBattle node drives it from received client input on the host.
		enemy.set("ai_enabled", false)
	if _is_radar_test_mode():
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
		GameConfig.register_runtime_aircraft_alias(player_alias, GameConfig.get_official_aircraft(player_id), true)
		player_id = player_alias
	elif not available.has(player_id):
		player_id = GameConfig.DEFAULT_AIRCRAFT_ID
	if GameConfig.selected_ai_aircraft_official and not GameConfig.get_official_aircraft(ai_id).is_empty():
		var ai_alias := "__official_ai__" + ai_id
		GameConfig.register_runtime_aircraft_alias(ai_alias, GameConfig.get_official_aircraft(ai_id), true)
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
	if _is_radar_test_mode():
		_setup_radar_test_spawn(player, enemy)
		return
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
	if bool(GameConfig.five_v_five_mode):
		_start_five_v_five_runtime()
		return
	if LanNetwork.match_active():
		var lan_battle: Node = load("res://scripts/lan_battle.gd").new()
		lan_battle.name = "LanBattle"
		add_child(lan_battle)
	if _is_radar_test_mode():
		_setup_radar_test_runtime()
	elif _should_use_formal_new_player_radar():
		_setup_formal_new_player_radar_runtime()
	if settlement_enabled and not _is_ai_vs_ai_mode() and not _is_radar_test_mode():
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
	var planes: Array = [_player, enemy]
	planes.append_array(_extra_enemies)
	var labels: Array[String] = ["本机", "敌机"]
	if _is_radar_test_mode() and _extra_enemies.size() == 2:
		labels = ["本机", "敌机 1", "敌机 2", "敌机 3"]
	var views: Array = []
	for index in range(planes.size()):
		views.append([index])
	views.append([-1])
	var controller := DEBUG_VIEW_SCRIPT.new()
	controller.name = "DebugViewController"
	add_child(controller)
	# One camera: own aircraft -> each other aircraft -> whole map -> own.
	# RADAR TEST starts at index 0 (the human player on the left).
	controller.call("setup", [camera], planes, views, labels)


func _is_radar_test_mode() -> bool:
	return bool(GameConfig.radar_test_mode)


func _should_use_formal_new_player_radar() -> bool:
	## Formal Classic 1v1 (Quickstart / Solo) now promotes the new player radar
	## + new AI path from Debug -> NEW CLASSIC. LAN, local PvP, RADAR TEST and
	## AI VS AI still keep the legacy path. The flag can be cleared for the
	## legacy regression fallback.
	if not bool(GameConfig.new_mechanics_classic_mode):
		return false
	if _is_radar_test_mode():
		return false
	if LanNetwork.match_active():
		return false
	if has_meta("pvp_shared_world"):
		return false
	if _is_ai_vs_ai_mode():
		return false
	if _player == null or not is_instance_valid(_player):
		return false
	return not bool(_player.get("ai_controlled"))


func _km_position(km: Vector2) -> Vector2:
	return Vector2(GameUnits.km_to_world_pixels(km.x), GameUnits.km_to_world_pixels(km.y))


func _five_official_aliases() -> Dictionary:
	## Registers one battle-scoped official alias per official aircraft. All 9
	## AI picks use these canonical snapshots, never modified local entries.
	var aliases: Dictionary = {}
	var official_ids: Array = GameConfig.get_official_aircraft_ids()
	for raw_id in official_ids:
		var official_id := str(raw_id)
		var alias_id := "__official_squad__" + official_id
		GameConfig.register_runtime_aircraft_alias(alias_id, GameConfig.get_official_aircraft(official_id), true)
		aliases[official_id] = alias_id
	return aliases


func _five_weighted_difficulty(rng: RandomNumberGenerator) -> int:
	## 5v5 AI: FullSim or ExPower, 50/50, independently per AI.
	return 2 if rng.randi_range(0, 1) == 0 else 3


func _prepare_five_v_five_battle(player: Node2D, enemy: Node2D) -> void:
	## Runs before either base fighter _ready. Only BLUE 1 (PlayerFighter) and
	## RED 1 (EnemyFighter) are scene-authored; SquadBattleController clones the
	## other 8 after ready. Base EnemyFighter must not create its legacy AI.
	GameConfig.clear_runtime_aircraft_aliases()
	var official_aliases := _five_official_aliases()
	var available: Array = GameConfig.get_aircraft_ids()
	var player_id := str(GameConfig.selected_player_aircraft_id)
	if GameConfig.selected_player_aircraft_official and not GameConfig.get_official_aircraft(player_id).is_empty():
		var player_alias := "__official_player__" + player_id
		GameConfig.register_runtime_aircraft_alias(player_alias, GameConfig.get_official_aircraft(player_id), true)
		player_id = player_alias
	elif not available.has(player_id):
		player_id = GameConfig.DEFAULT_AIRCRAFT_ID
	player.set("aircraft_id", player_id)
	enemy.set("ai_enabled", false)
	enemy.set("ai_controlled", true)
	# Existing player cannon loads its aircraft JSON from this export too.
	var player_cannon := get_node_or_null("BattleView/BattleViewport/World/CannonManager")
	if player_cannon != null:
		player_cannon.set("aircraft_id", player_id)
	var rng := RandomNumberGenerator.new()
	if spawn_seed == 0:
		rng.randomize()
	else:
		rng.seed = spawn_seed
	_five_y_center_km = rng.randf_range(FIVE_TEAM_CENTER_MIN_KM, FIVE_TEAM_CENTER_MAX_KM)
	var pool: Array = official_aliases.values() if not official_aliases.is_empty() else available
	_five_roster_blue_ids = [player_id]
	_five_roster_red_ids = []
	for _i in range(4):
		_five_roster_blue_ids.append(str(pool[rng.randi_range(0, pool.size() - 1)]))
	for _i in range(5):
		_five_roster_red_ids.append(str(pool[rng.randi_range(0, pool.size() - 1)]))
	_five_ai_difficulties = []
	for _i in range(9):
		_five_ai_difficulties.append(_five_weighted_difficulty(rng))
	var red_first_id := str(_five_roster_red_ids[0])
	enemy.set("aircraft_id", red_first_id)
	# Set the two scene-authored aircraft now so the camera's _ready sees the
	# final player spawn. The controller positions the clones when it creates them.
	var center_y_px := GameUnits.km_to_world_pixels(_five_y_center_km)
	player.position = Vector2(GameUnits.km_to_world_pixels(10.0), center_y_px)
	player.rotation = _rotation_facing_center(player.position)
	enemy.position = Vector2(GameUnits.km_to_world_pixels(90.0), center_y_px + GameUnits.km_to_world_pixels(-24.0))
	enemy.rotation = _rotation_facing_center(enemy.position)


func _start_five_v_five_runtime() -> void:
	var squad: Node = load("res://scripts/squad_battle_controller.gd").new()
	squad.name = "SquadBattleController"
	squad.set("blue_aircraft_ids", _five_roster_blue_ids.duplicate())
	squad.set("red_aircraft_ids", _five_roster_red_ids.duplicate())
	squad.set("ai_difficulties", _five_ai_difficulties.duplicate())
	squad.set("spawn_y_km", _five_y_center_km)
	add_child(squad)


func _rotation_facing_point(from_position: Vector2, to_position: Vector2) -> float:
	var direction := to_position - from_position
	if direction.length_squared() <= 0.000001:
		return 0.0
	return direction.normalized().angle() + PI * 0.5


func _setup_radar_test_spawn(player: Node2D, enemy: Node2D) -> void:
	# Player is manually flown on the left and faces right across the map.
	# The base EnemyFighter is the first cruise target; two more are cloned in
	# _ready, after the base node exists. All three face the player's spawn
	# point and hold a straight 700 km/h course with no AI.
	var player_pos := _km_position(RADAR_TEST_PLAYER_KM)
	player.position = player_pos
	player.rotation = PI * 0.5
	player.set("speed_kmh", RADAR_TEST_CRUISE_KMH)
	player.set("throttle_percent", 90.0)
	player.set("afterburner", false)
	player.set("straight_cruise_speed_kmh", 0.0)
	var enemy_pos := _km_position(RADAR_TEST_ENEMY_KM[0])
	enemy.position = enemy_pos
	enemy.rotation = _rotation_facing_point(enemy_pos, player_pos)
	enemy.set("straight_cruise_speed_kmh", RADAR_TEST_CRUISE_KMH)
	enemy.set("speed_kmh", RADAR_TEST_CRUISE_KMH)
	enemy.set("throttle_percent", 90.0)
	enemy.set("afterburner", false)


func _setup_radar_test_runtime() -> void:
	var world := get_node_or_null("BattleView/BattleViewport/World")
	if world == null or _player == null:
		return
	var base_enemy := world.get_node_or_null("EnemyFighter") as Node2D
	if base_enemy == null:
		return
	_extra_enemies = []
	for index in range(1, RADAR_TEST_ENEMY_KM.size()):
		var clone := base_enemy.duplicate() as Node2D
		if clone == null:
			continue
		clone.name = "EnemyFighter%d" % (index + 1)
		clone.set("ai_enabled", false)
		clone.set("ai_controlled", true)
		clone.set("player_path", NodePath("../PlayerFighter"))
		clone.set("aircraft_id", str(base_enemy.get("aircraft_id")))
		var enemy_position := _km_position(RADAR_TEST_ENEMY_KM[index])
		clone.position = enemy_position
		clone.rotation = _rotation_facing_point(enemy_position, _player.global_position)
		clone.set("straight_cruise_speed_kmh", RADAR_TEST_CRUISE_KMH)
		clone.set("speed_kmh", RADAR_TEST_CRUISE_KMH)
		clone.set("throttle_percent", 90.0)
		clone.set("afterburner", false)
		world.add_child(clone)
		# add_child triggers _ready; reassert the fixed test pose/speed.
		clone.position = enemy_position
		clone.rotation = _rotation_facing_point(enemy_position, _player.global_position)
		clone.set("speed_kmh", RADAR_TEST_CRUISE_KMH)
		_extra_enemies.append(clone)

	var targets: Array = [base_enemy]
	targets.append_array(_extra_enemies)
	_mount_player_new_radar(targets)
	_enemy_radar_systems = []
	var rwr_sources: Array = []
	for index in range(targets.size()):
		var enemy := targets[index] as Node2D
		if enemy == null:
			continue
		var enemy_radar := RADAR_SYSTEM_SCRIPT.new()
		enemy_radar.name = "EnemyRadarSystem%d" % (index + 1)
		enemy_radar.set("player_path", NodePath("../" + str(enemy.name)))
		enemy_radar.set("accept_input", false)
		enemy_radar.set("auto_lock_when_tracked", true)
		world.add_child(enemy_radar)
		enemy_radar.call("set_targets", [_player])
		_enemy_radar_systems.append(enemy_radar)
		rwr_sources.append({"radar": enemy_radar, "emitter": enemy})
	# The legacy single-target lock HUD/RWR would show stale 1v1 data here.
	_hide_legacy_player_lock_hud()
	var old_rwr := world.get_node_or_null("RwrHud") as CanvasItem
	if old_rwr != null:
		old_rwr.visible = false
		old_rwr.set_process(false)
	var old_enemy_missile_readout := get_node_or_null("EnemyMissileReadout") as CanvasItem
	if old_enemy_missile_readout != null:
		old_enemy_missile_readout.visible = false
		old_enemy_missile_readout.set_process(false)
	_mount_new_radar_visuals(rwr_sources, true)


func _setup_formal_new_player_radar_runtime() -> void:
	## Classic / Quickstart: first formal modes with the new player-facing
	## multi-target radar. The enemy AI, enemy weapons and enemy radar keep the
	## legacy interfaces (AI new-radar work is item 3).
	var world := get_node_or_null("BattleView/BattleViewport/World")
	if world == null or _player == null:
		return
	var enemy := world.get_node_or_null("EnemyFighter") as Node2D
	if enemy == null:
		return
	var targets: Array = [enemy]
	targets.append_array(_extra_enemies)
	var rwr_sources: Array = []
	for raw_enemy in targets:
		var enemy_aircraft := raw_enemy as Node2D
		if enemy_aircraft == null:
			continue
		var ai: Node = enemy_aircraft.get("ai_controller")
		if ai == null or not is_instance_valid(ai):
			continue
		var ai_radar = ai.get("_new_radar")
		if ai_radar != null and is_instance_valid(ai_radar):
			rwr_sources.append({"radar": ai_radar, "emitter": enemy_aircraft})
	_mount_player_new_radar(targets)
	_hide_legacy_player_lock_hud()
	if not rwr_sources.is_empty():
		var old_rwr := world.get_node_or_null("RwrHud") as CanvasItem
		if old_rwr != null:
			old_rwr.visible = false
			old_rwr.set_process(false)
	# Multi-source RWR uses the enemy AI's new radar snapshots. Fall back to the
	# legacy RwrHud only if no enemy new-radar source exists.
	_mount_new_radar_visuals(rwr_sources, not rwr_sources.is_empty())


func _mount_player_new_radar(targets: Array) -> void:
	var world := get_node_or_null("BattleView/BattleViewport/World")
	if world == null or _player == null:
		return
	_new_radar_system = RADAR_SYSTEM_SCRIPT.new()
	_new_radar_system.name = "RadarSystem"
	world.add_child(_new_radar_system)
	_new_radar_system.call("set_targets", targets)
	var missile_manager := world.get_node_or_null("MissileManager")
	if missile_manager != null and missile_manager.has_method("use_new_radar"):
		missile_manager.call("use_new_radar", _new_radar_system)
	var minimap := get_node_or_null("Minimap")
	if minimap != null and minimap.has_method("set_graded_radar"):
		minimap.call("set_graded_radar", _new_radar_system)


func _hide_legacy_player_lock_hud() -> void:
	var world := get_node_or_null("BattleView/BattleViewport/World")
	if world != null:
		var old_lock_bearing := world.get_node_or_null("LockBearing") as CanvasItem
		if old_lock_bearing != null:
			old_lock_bearing.visible = false
			old_lock_bearing.set_process(false)
	var old_lock_hud := get_node_or_null("LockHud") as CanvasItem
	if old_lock_hud != null:
		old_lock_hud.visible = false
		old_lock_hud.set_process(false)


func _mount_new_radar_visuals(rwr_sources: Array, mount_rwr: bool) -> void:
	var world := get_node_or_null("BattleView/BattleViewport/World")
	if world == null or _new_radar_system == null:
		return
	var marks := RADAR_MARKS_SCRIPT.new()
	marks.name = "RadarMarksWorld"
	marks.set("player_path", NodePath("../PlayerFighter"))
	marks.set("radar_system_path", NodePath("../RadarSystem"))
	marks.set("z_index", 10)
	world.add_child(marks)
	if mount_rwr:
		var rwr := RADAR_RWR_SCRIPT.new()
		rwr.name = "RadarRwrHud"
		rwr.set("player_path", NodePath("../PlayerFighter"))
		rwr.set("missile_manager_path", NodePath("../EnemyMissileManager"))
		rwr.set("z_index", 10)
		world.add_child(rwr)
		rwr.call("set_sources", rwr_sources)
		var battle_audio := get_node_or_null("BattleAudio")
		if battle_audio != null and battle_audio.has_method("attach_rwr_audio_source"):
			battle_audio.call("attach_rwr_audio_source", rwr)
	var readout := RADAR_READOUT_SCRIPT.new()
	readout.name = "RadarReadoutHud"
	readout.set("player_path", NodePath("../BattleView/BattleViewport/World/PlayerFighter"))
	readout.set("radar_system_path", NodePath("../BattleView/BattleViewport/World/RadarSystem"))
	add_child(readout)
	if _touch_controls != null:
		# Keep the readout below TouchControls / PauseMenu / DeathMenu overlays.
		move_child(readout, _touch_controls.get_index())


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
