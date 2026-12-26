extends Node

## UI / notification sounds (all CC0 1.0):
##   menu click      = Kenney UI Audio click1.ogg            (UI shortlist menu_click_01)
##   weapon switch   = StarNinjas click.9.ogg                (UI shortlist weapon_switch_04)
##   overheat/empty  = Kenney Interface Sounds error_005.ogg (UI shortlist overheat_warning_03)
##   reload complete = Kenney UI Audio switch22.ogg          (requested verbatim: switch22)
## Menu confirmations (mouse click or keyboard Enter/Space) share menu_click_01;
## hover and W/S selection are silent. No manual-reload-start or cooling sound.

const STREAM_MENU_CLICK := preload("res://assets/audio/ui_menu_click.ogg")
const STREAM_WEAPON_SWITCH := preload("res://assets/audio/ui_weapon_switch.ogg")
const STREAM_WARNING := preload("res://assets/audio/ui_warning.ogg")
const STREAM_RELOAD_COMPLETE := preload("res://assets/audio/ui_reload_complete.ogg")

@export var weapon_selection_path: NodePath
@export var cannon_manager_path: NodePath
@export var pause_menu_path: NodePath
@export var death_menu_path: NodePath
@export var menu_click_volume_db: float = -5.0
@export var weapon_switch_volume_db: float = -6.0
@export var warning_volume_db: float = -5.0
@export var reload_complete_volume_db: float = -5.0

var _menu_click_player: AudioStreamPlayer
var _weapon_switch_player: AudioStreamPlayer
var _warning_player: AudioStreamPlayer
var _reload_complete_player: AudioStreamPlayer


func _ready() -> void:
	# Pause menu lives in PROCESS_MODE_ALWAYS, so its click player must run while paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_menu_click_player = _make_player("MenuClickAudio", STREAM_MENU_CLICK, menu_click_volume_db)
	_weapon_switch_player = _make_player("WeaponSwitchAudio", STREAM_WEAPON_SWITCH, weapon_switch_volume_db)
	_warning_player = _make_player("WarningAudio", STREAM_WARNING, warning_volume_db)
	_reload_complete_player = _make_player("ReloadCompleteAudio", STREAM_RELOAD_COMPLETE, reload_complete_volume_db)

	var weapon_state := get_node_or_null(weapon_selection_path)
	if weapon_state != null and weapon_state.has_signal("weapon_changed"):
		weapon_state.connect("weapon_changed", Callable(self, "_on_weapon_changed"))
	else:
		push_warning("UiAudio: weapon selection / weapon_changed signal not found")

	var cannon := get_node_or_null(cannon_manager_path)
	if cannon != null:
		if cannon.has_signal("reload_started"):
			cannon.connect("reload_started", Callable(self, "_on_reload_started"))
		if cannon.has_signal("reload_finished"):
			cannon.connect("reload_finished", Callable(self, "_on_reload_finished"))
	else:
		push_warning("UiAudio: cannon manager not found")

	var pause_menu := get_node_or_null(pause_menu_path)
	if pause_menu != null and pause_menu.has_signal("menu_clicked"):
		pause_menu.connect("menu_clicked", Callable(self, "_on_menu_clicked"))
	else:
		push_warning("UiAudio: pause menu / menu_clicked signal not found")
	var death_menu := get_node_or_null(death_menu_path)
	if death_menu != null and death_menu.has_signal("menu_clicked"):
		death_menu.connect("menu_clicked", Callable(self, "_on_menu_clicked"))
	else:
		push_warning("UiAudio: death menu / menu_clicked signal not found")


func _make_player(node_name: String, stream: AudioStream, volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.stream = stream
	player.volume_db = volume_db
	add_child(player)
	return player


func _on_menu_clicked() -> void:
	_menu_click_player.play()


func _on_weapon_changed(_weapon: int) -> void:
	_weapon_switch_player.play()


func _on_reload_started(reason: String) -> void:
	# Overheat and ammunition exhaustion share the warning; manual R is silent,
	# and there is intentionally no cooling sound.
	if reason == "overheat" or reason == "empty":
		_warning_player.play()


func _on_reload_finished() -> void:
	_reload_complete_player.play()


func get_active_audio_state() -> Dictionary:
	return {
		"menu_click_playing": _menu_click_player != null and _menu_click_player.playing,
		"weapon_switch_playing": _weapon_switch_player != null and _weapon_switch_player.playing,
		"warning_playing": _warning_player != null and _warning_player.playing,
		"reload_complete_playing": _reload_complete_player != null and _reload_complete_player.playing,
	}
