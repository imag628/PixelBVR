extends Node

## Persistent LAN session (autoload). Stage 2: ENet direct-IP host/join,
## official lobby, and a host-authoritative two-aircraft flight sandbox.
## Weapons/damage sync is still disabled in this stage.

signal state_changed
signal lobby_changed
signal error_occurred(message: String)

const PROTOCOL_VERSION: int = 2
const DEFAULT_PORT: int = 7777
const CONNECT_TIMEOUT_SECONDS: float = 8.0
const MAX_NAME_LENGTH: int = 16

enum Role { NONE, HOST, CLIENT }
enum Phase { IDLE, HOSTING, CONNECTING, LOBBY, MATCH }

var role: int = Role.NONE
var phase: int = Phase.IDLE
var port: int = DEFAULT_PORT
var host_ip: String = ""
var pending_peer_id: int = 0
var joined_peer_id: int = 0
var last_error: String = ""

var host_aircraft_id: String = ""
var host_ready: bool = false
var client_aircraft_id: String = ""
var client_ready: bool = false
## Player-entered names. local_name survives leave() so the LAN page keeps the
## last typed value; host_name/client_name are the negotiated session names.
var local_name: String = ""
var host_name: String = ""
var client_name: String = ""
var match_seed: int = 0
var match_generation: int = 0
var _rematch_pending: bool = false
var remote_input: Dictionary = {}
var battle_snapshot: Dictionary = {}
var remote_actions: Array[String] = []

var _connect_timeout: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)
	_connect_multiplayer_signals()
	_reset_lobby()


func _connect_multiplayer_signals() -> void:
	var api := multiplayer
	if not api.peer_connected.is_connected(_on_peer_connected):
		api.peer_connected.connect(_on_peer_connected)
	if not api.peer_disconnected.is_connected(_on_peer_disconnected):
		api.peer_disconnected.connect(_on_peer_disconnected)
	if not api.connected_to_server.is_connected(_on_connected_to_server):
		api.connected_to_server.connect(_on_connected_to_server)
	if not api.connection_failed.is_connected(_on_connection_failed):
		api.connection_failed.connect(_on_connection_failed)
	if not api.server_disconnected.is_connected(_on_server_disconnected):
		api.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	if role == Role.CLIENT and phase == Phase.CONNECTING:
		_connect_timeout -= delta
		if _connect_timeout <= 0.0:
			_fail("CONNECTION TIMED OUT")


func _exit_tree() -> void:
	_close_peer()


func is_active() -> bool:
	return role != Role.NONE and phase != Phase.IDLE


func is_host() -> bool:
	return role == Role.HOST


func is_lobby() -> bool:
	return phase == Phase.LOBBY


func match_active() -> bool:
	return phase == Phase.MATCH


func can_start_match() -> bool:
	return role == Role.HOST and phase == Phase.LOBBY and both_ready()


func get_local_aircraft_id() -> String:
	if role == Role.HOST:
		return host_aircraft_id
	if role == Role.CLIENT:
		return client_aircraft_id
	return _default_official_aircraft()


func get_local_ready() -> bool:
	if role == Role.HOST:
		return host_ready
	if role == Role.CLIENT:
		return client_ready
	return false


func can_select_aircraft() -> bool:
	if role == Role.HOST:
		return phase == Phase.HOSTING or phase == Phase.LOBBY
	return role == Role.CLIENT and phase == Phase.LOBBY


func can_toggle_ready() -> bool:
	return phase == Phase.LOBBY


func both_ready() -> bool:
	return phase == Phase.LOBBY and host_ready and client_ready


func get_project_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "dev"))


func get_official_config_hash() -> String:
	var aircraft_hash := FileAccess.get_sha256("res://official/aircraft.json")
	var missiles_hash := FileAccess.get_sha256("res://official/missiles.json")
	if aircraft_hash.is_empty() or missiles_hash.is_empty():
		return "missing-official"
	return (aircraft_hash + "|" + missiles_hash).sha256_text()


func get_local_ipv4_addresses() -> Array[String]:
	var result: Array[String] = []
	for raw in IP.get_local_addresses():
		var address := str(raw)
		if not address.is_valid_ip_address() or address.contains(":"):
			continue
		if address.begins_with("127.") or address.begins_with("169.254."):
			continue
		if not result.has(address):
			result.append(address)
	return result


func _default_official_aircraft() -> String:
	var ids := GameConfig.get_official_aircraft_ids()
	if not ids.is_empty():
		return str(ids[0])
	return GameConfig.DEFAULT_AIRCRAFT_ID


func _reset_lobby() -> void:
	host_aircraft_id = _default_official_aircraft()
	client_aircraft_id = host_aircraft_id
	host_ready = false
	client_ready = false
	host_name = ""
	client_name = ""
	pending_peer_id = 0
	joined_peer_id = 0


func _close_peer() -> void:
	var peer := multiplayer.multiplayer_peer
	multiplayer.multiplayer_peer = null
	if peer != null:
		peer.close()


func host_game(port_number: int = DEFAULT_PORT) -> Error:
	if port_number < 1 or port_number > 65535:
		return ERR_INVALID_PARAMETER
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port_number, 1)
	if err != OK:
		last_error = "CANNOT HOST ON PORT %d (ERROR %d)" % [port_number, err]
		state_changed.emit()
		error_occurred.emit(last_error)
		return err
	multiplayer.multiplayer_peer = peer
	_connect_multiplayer_signals()
	role = Role.HOST
	phase = Phase.HOSTING
	port = port_number
	host_ip = ""
	last_error = ""
	_reset_lobby()
	host_name = sanitize_player_name(local_name, "HOST")
	client_name = sanitize_player_name("", "CLIENT")
	_sync_signals()
	return OK


func join_game(address: String, port_number: int = DEFAULT_PORT) -> Error:
	address = address.strip_edges()
	if address.is_empty() or port_number < 1 or port_number > 65535:
		last_error = "ENTER A VALID HOST IP AND PORT"
		state_changed.emit()
		error_occurred.emit(last_error)
		return ERR_INVALID_PARAMETER
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port_number)
	if err != OK:
		last_error = "CANNOT CONNECT TO %s:%d (ERROR %d)" % [address, port_number, err]
		state_changed.emit()
		error_occurred.emit(last_error)
		return err
	multiplayer.multiplayer_peer = peer
	_connect_multiplayer_signals()
	role = Role.CLIENT
	phase = Phase.CONNECTING
	host_ip = address
	port = port_number
	last_error = ""
	_connect_timeout = CONNECT_TIMEOUT_SECONDS
	_reset_lobby()
	client_name = sanitize_player_name(local_name, "CLIENT")
	_sync_signals()
	return OK


func leave() -> void:
	var had_session := role != Role.NONE or phase != Phase.IDLE
	var old_peer := multiplayer.multiplayer_peer
	if old_peer != null:
		multiplayer.multiplayer_peer = null
		old_peer.close()
	role = Role.NONE
	phase = Phase.IDLE
	last_error = ""
	_connect_timeout = 0.0
	match_seed = 0
	match_generation = 0
	_rematch_pending = false
	remote_input.clear()
	battle_snapshot.clear()
	remote_actions.clear()
	_reset_lobby()
	if had_session:
		lobby_changed.emit()
		state_changed.emit()


func _sync_signals() -> void:
	lobby_changed.emit()
	state_changed.emit()


func _fail(message: String) -> void:
	leave()
	last_error = message
	error_occurred.emit(message)
	state_changed.emit()


func _on_peer_connected(peer_id: int) -> void:
	if role != Role.HOST:
		return
	# Only one client is allowed; existing lobby peer rejects additional ones.
	if (joined_peer_id != 0 and peer_id != joined_peer_id) or (pending_peer_id != 0 and peer_id != pending_peer_id and joined_peer_id == 0):
		if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(peer_id)
		return
	pending_peer_id = peer_id
	last_error = ""
	state_changed.emit()


func _on_peer_disconnected(peer_id: int) -> void:
	if role != Role.HOST:
		return
	if peer_id == joined_peer_id:
		if phase == Phase.MATCH:
			_abort_match("CLIENT DISCONNECTED")
			return
		joined_peer_id = 0
		pending_peer_id = 0
		client_aircraft_id = host_aircraft_id if host_aircraft_id != "" else _default_official_aircraft()
		client_ready = false
		phase = Phase.HOSTING
		last_error = "CLIENT DISCONNECTED"
		lobby_changed.emit()
		state_changed.emit()
	elif peer_id == pending_peer_id:
		pending_peer_id = 0
		state_changed.emit()


func _on_connected_to_server() -> void:
	if role != Role.CLIENT:
		return
	# ENet transport connected; wait for the welcome RPC with a fresh budget.
	_connect_timeout = CONNECT_TIMEOUT_SECONDS
	call_deferred("_send_hello")


func _send_hello() -> void:
	if role != Role.CLIENT or phase != Phase.CONNECTING:
		return
	_rpc_hello.rpc_id(1, PROTOCOL_VERSION, get_project_version(), get_official_config_hash())
	state_changed.emit()


func set_local_name(name: String) -> void:
	local_name = sanitize_player_name(name, "")


func get_host_display_name() -> String:
	return sanitize_player_name(host_name, "HOST")


func get_client_display_name() -> String:
	return sanitize_player_name(client_name, "CLIENT")


static func sanitize_player_name(raw: String, fallback: String = "") -> String:
	var source := raw.replace("\r", " ").replace("\n", " ").replace("\t", " ")
	var out := ""
	for i in range(source.length()):
		var code := source.unicode_at(i)
		if code >= 32 and code != 127:
			out += source.substr(i, 1)
	out = out.strip_edges()
	while out.contains("  "):
		out = out.replace("  ", " ")
	if out.length() > MAX_NAME_LENGTH:
		out = out.substr(0, MAX_NAME_LENGTH).strip_edges()
	return out if not out.is_empty() else fallback


func _on_connection_failed() -> void:
	if role == Role.CLIENT:
		_fail("CONNECTION FAILED")


func _on_server_disconnected() -> void:
	if role == Role.CLIENT:
		if phase == Phase.MATCH:
			_abort_match("HOST DISCONNECTED")
			return
		_fail("HOST DISCONNECTED")


func _abort_match(reason: String) -> void:
	if phase != Phase.MATCH:
		return
	var tree := get_tree()
	if tree != null:
		tree.paused = false
	leave()
	last_error = reason
	error_occurred.emit(reason)
	state_changed.emit()
	if tree != null:
		tree.call_deferred("change_scene_to_file", "res://scenes/main_menu.tscn")


func start_match() -> bool:
	if not can_start_match():
		return false
	if joined_peer_id == 0:
		return false
	match_seed = (randi() & 0x7fffffff)
	if match_seed == 0:
		match_seed = 1
	match_generation = 0
	_rematch_pending = false
	remote_input.clear()
	battle_snapshot.clear()
	remote_actions.clear()
	phase = Phase.MATCH
	_prepare_local_selection(host_aircraft_id, client_aircraft_id)
	_rpc_start_match.rpc_id(joined_peer_id, host_aircraft_id, client_aircraft_id, match_seed)
	state_changed.emit()
	call_deferred("_enter_lan_battle")
	return true


func _prepare_local_selection(local_aircraft_id: String, remote_aircraft_id: String) -> void:
	GameConfig.ai_vs_ai_mode = false
	GameConfig.radar_test_mode = false
	GameConfig.new_mechanics_classic_mode = false
	GameConfig.five_v_five_mode = false
	GameConfig.selected_player_aircraft_id = local_aircraft_id
	GameConfig.selected_ai_aircraft_id = remote_aircraft_id
	GameConfig.selected_player_aircraft_official = true
	GameConfig.selected_ai_aircraft_official = true
	GameConfig.selected_ai_difficulty_index = 1


func _enter_lan_battle() -> void:
	if phase != Phase.MATCH:
		return
	if get_tree() != null:
		get_tree().change_scene_to_file("res://scenes/main.tscn")


## Called by the shared pause/death/mission menus in a LAN match. Either peer
## may request a rematch; the host chooses a fresh seed and both sides reload
## the battle scene with the same aircraft and the new host-authoritative seed.
func request_rematch() -> void:
	if phase != Phase.MATCH or joined_peer_id == 0:
		return
	if role == Role.HOST:
		_begin_lan_rematch()
	elif role == Role.CLIENT:
		_rpc_client_request_rematch.rpc_id(1, match_generation)


func _begin_lan_rematch() -> void:
	if role != Role.HOST or phase != Phase.MATCH or joined_peer_id == 0 or _rematch_pending:
		return
	_rematch_pending = true
	match_generation += 1
	match_seed = (randi() & 0x7fffffff)
	if match_seed == 0:
		match_seed = 1
	remote_input.clear()
	battle_snapshot.clear()
	remote_actions.clear()
	_prepare_local_selection(host_aircraft_id, client_aircraft_id)
	_rpc_rematch_start.rpc_id(joined_peer_id, host_aircraft_id, client_aircraft_id, match_seed, match_generation)
	_reload_lan_match()


func _reload_lan_match() -> void:
	var tree := get_tree()
	if tree == null:
		return
	tree.paused = false
	tree.call_deferred("reload_current_scene")
	call_deferred("_finish_lan_rematch_reload")


func _finish_lan_rematch_reload() -> void:
	_rematch_pending = false


func send_battle_input(payload: Dictionary) -> void:
	if role != Role.CLIENT or phase != Phase.MATCH:
		return
	if not _has_network_peer():
		return
	_rpc_client_battle_input.rpc_id(1, payload)


func send_battle_action(action: String) -> void:
	if role != Role.CLIENT or phase != Phase.MATCH:
		return
	if not _has_network_peer():
		return
	if not action in ["switch_weapon", "chaff", "reload"]:
		return
	_rpc_client_battle_action.rpc_id(1, action)


func take_remote_actions() -> Array:
	var out: Array = remote_actions.duplicate()
	remote_actions.clear()
	return out


func broadcast_battle_snapshot(snapshot: Dictionary) -> void:
	if role != Role.HOST or phase != Phase.MATCH or joined_peer_id == 0:
		return
	if not _has_network_peer():
		return
	_rpc_battle_snapshot.rpc_id(joined_peer_id, snapshot)


func _has_network_peer() -> bool:
	# OfflineMultiplayerPeer is the default in tests/headless setup. A real
	# host/client always has an ENetMultiplayerPeer by the time a match starts.
	var peer := multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer)


func _handshake_error(protocol: int, game_version: String, config_hash: String) -> String:
	if protocol != PROTOCOL_VERSION:
		return "PROTOCOL MISMATCH"
	if config_hash != get_official_config_hash():
		return "OFFICIAL CONFIG MISMATCH — UPDATE GAME"
	if game_version != get_project_version():
		return "VERSION MISMATCH — HOST %s, CLIENT %s" % [get_project_version(), game_version]
	return ""


func _snapshot() -> Dictionary:
	return {
		"host_aircraft_id": host_aircraft_id,
		"host_ready": host_ready,
		"client_aircraft_id": client_aircraft_id,
		"client_ready": client_ready,
		"host_name": host_name,
		"client_name": client_name,
		"client_joined": joined_peer_id != 0 or phase == Phase.LOBBY,
	}


func _apply_snapshot(data: Dictionary) -> void:
	host_aircraft_id = str(data.get("host_aircraft_id", host_aircraft_id))
	client_aircraft_id = str(data.get("client_aircraft_id", client_aircraft_id))
	host_ready = bool(data.get("host_ready", false))
	client_ready = bool(data.get("client_ready", false))
	host_name = str(data.get("host_name", host_name))
	client_name = str(data.get("client_name", client_name))


func _broadcast_lobby() -> void:
	lobby_changed.emit()
	state_changed.emit()
	if role == Role.HOST and phase == Phase.LOBBY and joined_peer_id != 0:
		_rpc_lobby_state.rpc_id(joined_peer_id, _snapshot())


func request_local_aircraft(aircraft_id: String) -> bool:
	if not can_select_aircraft():
		return false
	if not GameConfig.get_official_aircraft_ids().has(aircraft_id):
		return false
	if role == Role.HOST:
		if aircraft_id == host_aircraft_id:
			return true
		host_aircraft_id = aircraft_id
		host_ready = false
		_broadcast_lobby()
		return true
	if role == Role.CLIENT:
		if phase != Phase.LOBBY:
			return false
		client_aircraft_id = aircraft_id
		client_ready = false
		lobby_changed.emit()
		_rpc_client_update.rpc_id(1, client_aircraft_id, client_ready)
		state_changed.emit()
		return true
	return false


func request_local_ready(value: bool) -> void:
	if not can_toggle_ready():
		return
	if role == Role.HOST:
		if host_ready == value:
			return
		host_ready = value
		_broadcast_lobby()
	elif role == Role.CLIENT:
		client_ready = value
		lobby_changed.emit()
		_rpc_client_update.rpc_id(1, client_aircraft_id, client_ready)
		state_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(protocol: int, game_version: String, config_hash: String) -> void:
	if role != Role.HOST:
		return
	var sender := multiplayer.get_remote_sender_id()
	if joined_peer_id != 0 and sender != joined_peer_id:
		_rpc_reject.rpc_id(sender, "LOBBY IS FULL")
		return
	var reason := _handshake_error(protocol, game_version, config_hash)
	if not reason.is_empty():
		_rpc_reject.rpc_id(sender, reason)
		return
	joined_peer_id = sender
	pending_peer_id = sender
	client_aircraft_id = _default_official_aircraft()
	client_ready = false
	client_name = sanitize_player_name("", "CLIENT")
	phase = Phase.LOBBY
	last_error = ""
	_rpc_welcome.rpc_id(sender, _snapshot())
	_broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_welcome(snapshot: Dictionary) -> void:
	if role != Role.CLIENT:
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	_apply_snapshot(snapshot)
	joined_peer_id = 1
	pending_peer_id = 1
	phase = Phase.LOBBY
	last_error = ""
	_rpc_client_set_name.rpc_id(1, local_name)
	_broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_client_set_name(player_name: String) -> void:
	if role != Role.HOST or phase != Phase.LOBBY:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0 or sender != joined_peer_id:
		return
	client_name = sanitize_player_name(player_name, "CLIENT")
	_broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_reject(reason: String) -> void:
	if role != Role.CLIENT:
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	_fail(reason)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_client_update(aircraft_id: String, ready: bool) -> void:
	if role != Role.HOST or phase != Phase.LOBBY:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0 or sender != joined_peer_id:
		return
	if not GameConfig.get_official_aircraft_ids().has(aircraft_id):
		return
	if aircraft_id != client_aircraft_id:
		client_aircraft_id = aircraft_id
		client_ready = false
	else:
		client_ready = ready
	_broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_lobby_state(snapshot: Dictionary) -> void:
	if role != Role.CLIENT:
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	_apply_snapshot(snapshot)
	lobby_changed.emit()
	state_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_client_battle_action(action: String) -> void:
	if role != Role.HOST or phase != Phase.MATCH:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0 or sender != joined_peer_id:
		return
	if action in ["switch_weapon", "chaff", "reload"]:
		remote_actions.append(action)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_start_match(host_id: String, client_id: String, seed_value: int) -> void:
	if role != Role.CLIENT or phase != Phase.LOBBY:
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	host_aircraft_id = host_id
	client_aircraft_id = client_id
	match_seed = maxi(1, seed_value)
	match_generation = 0
	_rematch_pending = false
	remote_input.clear()
	battle_snapshot.clear()
	phase = Phase.MATCH
	_prepare_local_selection(client_aircraft_id, host_aircraft_id)
	state_changed.emit()
	call_deferred("_enter_lan_battle")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_client_request_rematch(generation: int) -> void:
	if role != Role.HOST or phase != Phase.MATCH:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0 or sender != joined_peer_id:
		return
	if generation != match_generation:
		return
	_begin_lan_rematch()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_rematch_start(host_id: String, client_id: String, seed_value: int, generation: int) -> void:
	if role != Role.CLIENT or phase != Phase.MATCH:
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	if generation <= match_generation:
		return
	host_aircraft_id = host_id
	client_aircraft_id = client_id
	match_seed = maxi(1, seed_value)
	match_generation = generation
	_rematch_pending = false
	remote_input.clear()
	battle_snapshot.clear()
	remote_actions.clear()
	_prepare_local_selection(client_aircraft_id, host_aircraft_id)
	_reload_lan_match()


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_client_battle_input(payload: Dictionary) -> void:
	if role != Role.HOST or phase != Phase.MATCH:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0 or sender != joined_peer_id:
		return
	remote_input = {
		"steer": clampf(float(payload.get("steer", 0.0)), -1.0, 1.0),
		"throttle": clampf(float(payload.get("throttle", 90.0)), 0.0, 100.0),
		"afterburner": bool(payload.get("afterburner", false)),
		"fire": bool(payload.get("fire", false)),
	}


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_battle_snapshot(snapshot: Dictionary) -> void:
	if role != Role.CLIENT or phase != Phase.MATCH:
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	battle_snapshot = snapshot
