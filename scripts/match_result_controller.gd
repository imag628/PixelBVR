extends Node

## Single-player Classic 1v1 and LAN mission settlement.
## When the local player's enemy dies, wait 10 seconds. If the local player
## dies during the wait, the existing DeathMenu owns the SPLASHED flow and no
## mission result is shown. Otherwise the shared overlay fades in with the
## two-line MISSION / ACCOMPLISHED title.

const ENEMY_DEATH_DELAY_SECONDS := 10.0
const OVERLAY_SCRIPT := preload("res://scripts/pvp_overlay.gd")
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"

var _player: Node2D
var _enemy: Node2D
var _overlay: Control
var _countdown_active: bool = false
var _elapsed: float = 0.0
var _shown: bool = false
var _menu_action_pending: bool = false


func _ready() -> void:
	var parent := get_parent()
	if parent == null:
		return
	_player = parent.get_node_or_null("BattleView/BattleViewport/World/PlayerFighter") as Node2D
	_enemy = parent.get_node_or_null("BattleView/BattleViewport/World/EnemyFighter") as Node2D
	call_deferred("_create_overlay")


func _create_overlay() -> void:
	if _overlay != null or get_parent() == null:
		return
	_overlay = OVERLAY_SCRIPT.new()
	_overlay.name = "MatchResultOverlay"
	get_parent().add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.connect("restart_requested", Callable(self, "_on_rematch_requested"))
	_overlay.connect("rematch_requested", Callable(self, "_on_rematch_requested"))
	_overlay.connect("main_menu_requested", Callable(self, "_on_main_menu_requested"))


func _process(delta: float) -> void:
	if _shown or _player == null or _enemy == null or _overlay == null:
		return
	# SPLASHED remains the responsibility of the existing DeathMenu. Never
	# start or finish a mission result after the local player has died.
	if not bool(_player.get("alive")):
		return
	if bool(_enemy.get("alive")):
		return
	if not _countdown_active:
		_countdown_active = true
		_elapsed = 0.0
	_elapsed += delta
	if _elapsed >= ENEMY_DEATH_DELAY_SECONDS:
		_show_mission()


func _show_mission() -> void:
	if _shown or _overlay == null:
		return
	if _player == null or _enemy == null or not is_instance_valid(_player) or not is_instance_valid(_enemy):
		return
	if not bool(_player.get("alive")) or bool(_enemy.get("alive")):
		return
	_shown = true
	# The single-player pause menu also runs with PROCESS_MODE_ALWAYS. Hide it
	# and stop its input so Esc cannot open PAUSED on top of the mission result.
	var parent := get_parent()
	if parent != null:
		var pause_menu := parent.get_node_or_null("PauseMenu") as Control
		if pause_menu != null:
			pause_menu.visible = false
			pause_menu.set_process_input(false)
	get_tree().paused = true
	_overlay.call("open_mission")


func _on_rematch_requested() -> void:
	if _menu_action_pending:
		return
	_menu_action_pending = true
	call_deferred("_finish_rematch_request")


func _finish_rematch_request() -> void:
	if LanNetwork.match_active():
		LanNetwork.request_rematch()
		return
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_main_menu_requested() -> void:
	if _menu_action_pending:
		return
	_menu_action_pending = true
	call_deferred("_finish_main_menu_request")


func _finish_main_menu_request() -> void:
	if LanNetwork.match_active():
		LanNetwork.leave()
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
