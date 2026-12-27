extends "res://scripts/flight_controller.gd"

## AI-driven fighter wrapper. Flight physics, radar lock state and the AI
## controller hook now live in FlightController, so the same AI can drive either
## side of a duel. This subclass simply selects the legacy right-side defaults
## (AI enabled, EnemyAI) while the left-side spectator AI is attached by
## MatchController with explicitly injected player-side weapon references.

@export var player_path: NodePath
@export var ai_enabled: bool = true

var _player: Node2D


func _ready() -> void:
	_apply_cmdline_overrides()
	ai_controlled = true
	debug_loadout_hotkeys = false
	super._ready()
	_player = get_node_or_null(player_path) as Node2D
	if _player == null:
		push_warning("EnemyFighter: missing player node")
	set_radar_target(_player)
	if ai_enabled:
		attach_ai_controller({}, "EnemyAI")


func _apply_cmdline_overrides() -> void:
	ai_difficulty_index = clampi(GameConfig.selected_ai_difficulty_index, 0, 3)
	var args: Array = []
	args.append_array(OS.get_cmdline_args())
	args.append_array(OS.get_cmdline_user_args())
	for arg in args:
		var text := str(arg)
		if text.begins_with("--ai-difficulty="):
			var name := text.get_slice("=", 1).strip_edges().to_lower()
			var names := ["arcade", "realistic", "fullsim", "expower"]
			var idx := names.find(name)
			if idx >= 0:
				ai_difficulty_index = idx
		elif text.begins_with("--ai-seed="):
			ai_seed = int(text.get_slice("=", 1))
