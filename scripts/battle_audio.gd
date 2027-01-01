extends Node

## Battle SFX for the selected CC0 assets:
##   cannon fire   = ShootShort_s01.wav            (shortlist 04; volume lowered to 60%)
##   cannon hit    = metal_hit_05.ogg              (realistic shortlist 13)
##   aircraft boom = Explosion (qubodup, Freesound) (realistic shortlist 18, HQ MP3 preview)
##   missile launch= missile_launch_04...mp3       (radar/launch shortlist 04)
##   chaff release = missile_launch_02...mp3       (radar/launch shortlist 02; 60% level)
##   missile warn  = radar_warning_02...mp3        (radar/launch shortlist 02; looping while any active threat)
##   radar lock    = radar_warning_08...mp3        (radar/launch shortlist 08; one pulse per white-ring brightest)
## Small round-robin pools let rapid fire / launches / chaff overlap without
## cutting each other off. World-space sources fade with distance to the player.

const STREAM_CANNON_FIRE := preload("res://assets/audio/cannon_fire.wav")
const STREAM_CANNON_HIT := preload("res://assets/audio/cannon_hit.ogg")
const STREAM_AIRCRAFT_DESTROYED := preload("res://assets/audio/aircraft_destroyed.mp3")
const STREAM_MISSILE_LAUNCH := preload("res://assets/audio/missile_launch.mp3")
const STREAM_CHAFF_RELEASE := preload("res://assets/audio/chaff_release.mp3")
const STREAM_MISSILE_WARNING := preload("res://assets/audio/missile_warning_loop.wav")
const STREAM_RADAR_LOCK_WARNING := preload("res://assets/audio/radar_lock_warning.wav")

@export var cannon_manager_path: NodePath
@export var enemy_path: NodePath
@export var player_path: NodePath
@export var missile_manager_path: NodePath
@export var enemy_missile_manager_path: NodePath
@export var chaff_field_path: NodePath
@export var rwr_hud_path: NodePath

@export var fire_voices: int = 6
@export var hit_voices: int = 6
@export var missile_launch_voices: int = 4
@export var chaff_release_voices: int = 4
@export var lock_warning_voices: int = 2
## World-space sounds fade linearly with distance to the player and become
## inaudible at this distance (5 km). Player-originating sounds are full volume.
@export var hearing_distance_km: float = 5.0
## 60% of the previous -4 dB level: -4 + 20*log10(0.6) = -8.43697 dB.
@export var fire_volume_db: float = -8.437
@export var hit_volume_db: float = -5.0
@export var explosion_volume_db: float = -2.0
@export var missile_launch_volume_db: float = -4.0
## 60% of the missile-launch base level: -4 + 20*log10(0.6) = -8.43697 dB.
@export var chaff_release_volume_db: float = -8.437
# Relative to the previous -5.0 dB: enemy missile warning +10% linear amplitude
# (-5 + 20*log10(1.1) = -4.172 dB); enemy tracking warning -10% (-5 + 20*log10(0.9) = -5.915 dB).
@export var missile_warning_volume_db: float = -4.172
@export var lock_warning_volume_db: float = -5.915

var _fire_players: Array[AudioStreamPlayer] = []
var _hit_players: Array[AudioStreamPlayer] = []
var _missile_launch_players: Array[AudioStreamPlayer] = []
var _chaff_release_players: Array[AudioStreamPlayer] = []
var _lock_warning_players: Array[AudioStreamPlayer] = []
var _explosion_player: AudioStreamPlayer
var _missile_warning_player: AudioStreamPlayer
var _fire_next: int = 0
var _hit_next: int = 0
var _pool_next: Dictionary = {}
var _player: Node2D
var _enemy_missiles: Node
var _rwr_audio_sources: Array[Node] = []


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node2D
	_build_voice_pool(_fire_players, STREAM_CANNON_FIRE, maxi(fire_voices, 1), fire_volume_db)
	_build_voice_pool(_hit_players, STREAM_CANNON_HIT, maxi(hit_voices, 1), hit_volume_db)
	_build_voice_pool(_missile_launch_players, STREAM_MISSILE_LAUNCH, maxi(missile_launch_voices, 1), missile_launch_volume_db)
	_build_voice_pool(_chaff_release_players, STREAM_CHAFF_RELEASE, maxi(chaff_release_voices, 1), chaff_release_volume_db)
	_build_voice_pool(_lock_warning_players, STREAM_RADAR_LOCK_WARNING, maxi(lock_warning_voices, 1), lock_warning_volume_db)

	_explosion_player = AudioStreamPlayer.new()
	_explosion_player.name = "ExplosionAudio"
	_explosion_player.stream = STREAM_AIRCRAFT_DESTROYED
	_explosion_player.volume_db = explosion_volume_db
	add_child(_explosion_player)

	_enable_loop(STREAM_MISSILE_WARNING)
	_missile_warning_player = AudioStreamPlayer.new()
	_missile_warning_player.name = "MissileWarningLoopAudio"
	_missile_warning_player.stream = STREAM_MISSILE_WARNING
	_missile_warning_player.volume_db = missile_warning_volume_db
	add_child(_missile_warning_player)

	var cannon := get_node_or_null(cannon_manager_path)
	if cannon != null:
		if cannon.has_signal("cannon_fired"):
			cannon.connect("cannon_fired", Callable(self, "_on_cannon_fired"))
		if cannon.has_signal("cannon_hit_aircraft"):
			cannon.connect("cannon_hit_aircraft", Callable(self, "_on_cannon_hit"))
	else:
		push_warning("BattleAudio: cannon manager not found")
	if not GameConfig.five_v_five_mode:
		var enemy := get_node_or_null(enemy_path)
		if enemy != null and enemy.has_signal("destroyed"):
			enemy.connect("destroyed", Callable(self, "_on_aircraft_destroyed"))
		else:
			push_warning("BattleAudio: enemy / destroyed signal not found")
		if _player != null and _player.has_signal("destroyed"):
			_player.connect("destroyed", Callable(self, "_on_aircraft_destroyed"))
	if _player != null and _player.has_signal("cannon_hit_taken"):
		_player.connect("cannon_hit_taken", Callable(self, "_on_cannon_hit"))

	var missile_manager := get_node_or_null(missile_manager_path)
	if missile_manager != null and missile_manager.has_signal("missile_fired"):
		missile_manager.connect("missile_fired", Callable(self, "_on_player_missile_fired"))
	_enemy_missiles = get_node_or_null(enemy_missile_manager_path)
	if _enemy_missiles != null and _enemy_missiles.has_signal("enemy_missile_fired"):
		_enemy_missiles.connect("enemy_missile_fired", Callable(self, "_on_enemy_missile_fired"))

	var chaff := get_node_or_null(chaff_field_path)
	if chaff != null and chaff.has_signal("chaff_deployed"):
		chaff.connect("chaff_deployed", Callable(self, "_on_chaff_deployed"))

	var rwr := get_node_or_null(rwr_hud_path)
	if rwr != null and rwr.has_signal("lock_tone_peak"):
		rwr.connect("lock_tone_peak", Callable(self, "_on_lock_tone_peak"))


## RadarRwrHud is created after BattleAudio's _ready by MatchController (and by
## the 5v5 controller), so those owners call this once after adding the node.
## It reuses the exact legacy radar-lock stream, voice pool and volume.
func attach_rwr_audio_source(rwr: Node) -> void:
	if rwr == null or not is_instance_valid(rwr):
		return
	if not rwr.has_signal("lock_tone_peak"):
		return
	var callback := Callable(self, "_on_lock_tone_peak")
	if not rwr.is_connected("lock_tone_peak", callback):
		rwr.connect("lock_tone_peak", callback)
	if not _rwr_audio_sources.has(rwr):
		_rwr_audio_sources.append(rwr)


func _enable_loop(stream: AudioStream) -> void:
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(round(wav.get_length() * float(wav.mix_rate)))


func _build_voice_pool(pool: Array[AudioStreamPlayer], stream: AudioStream, voices: int, volume_db: float) -> void:
	for i in range(voices):
		var player := AudioStreamPlayer.new()
		player.name = "Voice%d" % i
		player.stream = stream
		player.volume_db = volume_db
		add_child(player)
		pool.append(player)


func _process(_delta: float) -> void:
	if _missile_warning_player == null:
		return
	var warning_active := false
	# New multi-source RWRs: any red wedge (including several 5v5 enemy missile
	# managers) drives the same legacy loop. The old manager check below stays
	# as the fallback for legacy RwrHud modes, so LAN/PvP keep their old path.
	for raw_rwr in _rwr_audio_sources:
		var rwr := raw_rwr as Node
		if rwr == null or not is_instance_valid(rwr):
			continue
		if rwr.has_method("has_active_missile_warning") and bool(rwr.call("has_active_missile_warning")):
			warning_active = true
			break
	if _player != null and bool(_player.get("alive")) and _enemy_missiles != null and is_instance_valid(_enemy_missiles):
		if not warning_active and _enemy_missiles.has_method("get_active_radar_threats"):
			var threats: Array = _enemy_missiles.call("get_active_radar_threats")
			warning_active = not threats.is_empty()
	if warning_active:
		if not _missile_warning_player.playing:
			_missile_warning_player.play()
	elif _missile_warning_player.playing:
		# One shared loop voice: multiple threats never stack, and the loop
		# stops immediately when no active-radar threat remains.
		_missile_warning_player.stop()


func _on_cannon_fired() -> void:
	var origin: Vector2 = _player.global_position if _player != null else Vector2.ZERO
	_play_fire_voice(origin, false)


## Entry point for the future enemy cannon: same fire pool/sound as the player,
## attenuated linearly with distance to the player (silent at hearing_distance).
func play_enemy_cannon_fire(world_position: Vector2) -> void:
	_play_fire_voice(world_position, true)


func _play_fire_voice(world_position: Vector2, attenuate: bool) -> void:
	var gain := get_attenuation_gain(world_position) if attenuate else 1.0
	if gain <= 0.0001:
		return
	var chosen := _pick_pool_voice(_fire_players, true)
	if chosen != null:
		chosen.volume_db = fire_volume_db + linear_to_db(gain)
		chosen.play()


func _on_cannon_hit(hit_position: Vector2) -> void:
	var gain := get_attenuation_gain(hit_position)
	if gain <= 0.0001:
		return
	var player := _pick_pool_voice(_hit_players, false)
	if player != null:
		player.volume_db = hit_volume_db + linear_to_db(gain)
		player.play()


func _on_player_missile_fired(missile: Node2D) -> void:
	if missile == null or not is_instance_valid(missile):
		return
	_play_world_pool(_missile_launch_players, "missile_launch", missile_launch_volume_db, missile.global_position)


func _on_enemy_missile_fired(missile: Node2D) -> void:
	if missile == null or not is_instance_valid(missile):
		return
	_play_world_pool(_missile_launch_players, "missile_launch", missile_launch_volume_db, missile.global_position)


func _on_chaff_deployed(_owner_id: String, world_position: Vector2) -> void:
	# Player chaff is at distance 0 (full level); AI chaff attenuates by distance.
	_play_world_pool(_chaff_release_players, "chaff_release", chaff_release_volume_db, world_position)


## One-shot lock pulse. It is deliberately never stopped when the white annulus
## disappears: the already-started round finishes naturally.
func _on_lock_tone_peak() -> void:
	var chosen := _pick_rotating_voice(_lock_warning_players, "lock_warning")
	if chosen != null:
		chosen.volume_db = lock_warning_volume_db
		chosen.play()


func _play_world_pool(pool: Array[AudioStreamPlayer], key: String, base_volume_db: float, world_position: Vector2) -> void:
	if pool.is_empty():
		return
	var gain := get_attenuation_gain(world_position)
	if gain <= 0.0001:
		return
	var chosen := _pick_rotating_voice(pool, key)
	if chosen != null:
		chosen.volume_db = base_volume_db + linear_to_db(gain)
		chosen.play()


func _pick_rotating_voice(pool: Array[AudioStreamPlayer], key: String) -> AudioStreamPlayer:
	if pool.is_empty():
		return null
	for player in pool:
		if not player.playing:
			return player
	var next_index := int(_pool_next.get(key, 0))
	var chosen := pool[next_index % pool.size()]
	_pool_next[key] = next_index + 1
	return chosen


func _on_aircraft_destroyed(world_position: Vector2) -> void:
	play_aircraft_explosion(world_position)


## Reusable 5v5 entry point (SquadBattleController calls it once for every
## destroyed unit). Explosion sound is positional in every mode: all 5v5
## units share the original 5 km distance attenuation.
func play_aircraft_explosion(world_position: Vector2) -> void:
	if _explosion_player == null:
		return
	var gain := get_attenuation_gain(world_position)
	if gain <= 0.0001:
		return
	_explosion_player.volume_db = explosion_volume_db + linear_to_db(gain)
	_explosion_player.play()


## Linear distance attenuation: 0 dB-equivalent gain at 0 km, 0.5 at 2.5 km,
## and zero at/after hearing_distance_km (default 5 km). Volume is applied in
## decibels as base_volume_db + linear_to_db(gain).
func get_attenuation_gain(world_position: Vector2) -> float:
	if _player == null or hearing_distance_km <= 0.0:
		return 1.0
	var distance_km := _player.global_position.distance_to(world_position) / GameUnits.PIXELS_PER_KM
	return clampf(1.0 - distance_km / hearing_distance_km, 0.0, 1.0)


func _pick_pool_voice(pool: Array[AudioStreamPlayer], advance_fire_index: bool) -> AudioStreamPlayer:
	if pool.is_empty():
		return null
	for player in pool:
		if not player.playing:
			return player
	var chosen: AudioStreamPlayer
	if advance_fire_index:
		chosen = pool[_fire_next % pool.size()]
		_fire_next += 1
	else:
		chosen = pool[_hit_next % pool.size()]
		_hit_next += 1
	return chosen


func get_active_voice_counts() -> Dictionary:
	var fire := 0
	var hit := 0
	for player in _fire_players:
		if player.playing:
			fire += 1
	for player in _hit_players:
		if player.playing:
			hit += 1
	var launcher := 0
	for player in _missile_launch_players:
		if player.playing:
			launcher += 1
	var chaff := 0
	for player in _chaff_release_players:
		if player.playing:
			chaff += 1
	var lock_warning := 0
	for player in _lock_warning_players:
		if player.playing:
			lock_warning += 1
	return {
		"fire_playing": fire,
		"fire_voices": _fire_players.size(),
		"hit_playing": hit,
		"hit_voices": _hit_players.size(),
		"explosion_playing": _explosion_player != null and _explosion_player.playing,
		"missile_launch_playing": launcher,
		"missile_launch_voices": _missile_launch_players.size(),
		"chaff_playing": chaff,
		"chaff_voices": _chaff_release_players.size(),
		"lock_warning_playing": lock_warning,
		"lock_warning_voices": _lock_warning_players.size(),
		"missile_warning_playing": _missile_warning_player != null and _missile_warning_player.playing,
	}
