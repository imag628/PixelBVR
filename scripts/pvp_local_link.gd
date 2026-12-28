extends RefCounted

## In-process transport with the same small surface as LanNetwork's battle
## channels. The left-side authority bridge broadcasts snapshots; the right-side
## mirror bridge sends P2 input/actions. No ENet or network singleton is used.

var is_host_side: bool = true
var peer: RefCounted
var remote_input: Dictionary = {}
var battle_snapshot: Dictionary = {}
var remote_actions: Array[String] = []


func match_active() -> bool:
	return true


func is_host() -> bool:
	return is_host_side


func broadcast_battle_snapshot(snapshot: Dictionary) -> void:
	if is_host_side and peer != null:
		peer.battle_snapshot = snapshot


func send_battle_input(payload: Dictionary) -> void:
	if not is_host_side and peer != null:
		peer.remote_input = payload


func send_battle_action(action: String) -> void:
	if not is_host_side and peer != null and action in ["switch_weapon", "chaff", "reload"]:
		peer.remote_actions.append(action)


func take_remote_actions() -> Array:
	var out: Array = remote_actions.duplicate()
	remote_actions.clear()
	return out
