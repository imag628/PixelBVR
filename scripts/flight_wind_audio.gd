extends Node

## Continuous flight wind for the player. Uses the selected AI-generated take 01,
## prepared as a gapless 8.8 s WAV loop (trimmed edges + 0.8 s equal-power
## crossfade in assets/audio/flight_wind_loop.wav).
##
## Volume model (all exported, no hard-coded 9G):
##   speed_t      = clamp((speed_kmh - speed_floor_kmh) / (ceiling - speed_floor_kmh), 0, 1)
##   speed_db     = lerp(min_volume_db, max_volume_db, speed_t)
##   g_ratio      = clamp(abs(current_g) / player.max_g, 0, 1)
##   g_response   = g_ratio ^ g_response_exponent               (default sqrt curve)
##   g_amplitude  = lerp(1.0, full_g_amplitude, g_response)     (default 1.0 -> 4.0)
##   volume_db    = speed_db + linear_to_db(g_amplitude) + linear_to_db(overall_gain)
##   pitch_scale  = wind_pitch_scale * speed pitch lerp * G pitch lerp
## Speed at or below the floor uses min_volume_db (never gets quieter); above it
## the wind gets progressively louder up to the aircraft's ab_top_speed_kmh.
## At the same speed, full G (player.max_g) is now 4.0x the linear amplitude of
## 0 G. The sqrt curve makes partial G audible much sooner. Speed/G also raise
## pitch slightly as a limiter-independent cue; all of this uses player.max_g.
## overall_gain_amplitude (default 3.0 = original 1.5 x 2) raises every speed/G
## case by 100% relative to the previous wind level. A dedicated FlightWind bus
## has a hard limiter at -0.1 dBFS so boosted peaks never hard-clip.
## wind_pitch_scale (default 4.0) raises the whole wind spectrum: the source is
## almost pure sub-bass (97.5% of energy below 60 Hz), so small pitch changes
## are inaudible. At 4x the spectral centroid moves from ~15 Hz to ~62 Hz and
## the 8.8 s source loop plays in 2.2 s. Volume formulas are unchanged.

const STREAM_WIND := preload("res://assets/audio/flight_wind_loop.wav")

@export var player_path: NodePath
@export var speed_floor_kmh: float = 400.0
## 0 = use the player's own ab_top_speed_kmh (different aircraft can differ).
@export var speed_ceiling_override_kmh: float = 0.0
@export var fallback_speed_ceiling_kmh: float = 1500.0
## Speed is now only a small correction: 4 dB across the whole speed envelope.
@export var min_volume_db: float = -24.0
@export var max_volume_db: float = -20.0
## Linear amplitude ratio at player.max_g compared with 0 G (was 1.5x).
@export var full_g_amplitude: float = 4.0
## 0.5 = sqrt curve: partial G responds earlier; endpoints stay 1.0 -> full_g_amplitude.
@export_range(0.1, 1.0, 0.01) var g_response_exponent: float = 0.5
## Global linear amplitude multiplier applied to every speed/G combination.
@export var overall_gain_amplitude: float = 3.0
## Playback frequency multiplier. 4.0 = +24 semitones / two octaves.
@export_range(0.25, 8.0, 0.01) var wind_pitch_scale: float = 4.0
## Extra pitch multipliers driven by speed and G (0G); audible cues independent of limiting.
@export var speed_pitch_min_scale: float = 0.97
@export var speed_pitch_max_scale: float = 1.03
@export var full_g_pitch_multiplier: float = 1.12

const WIND_BUS_NAME := "FlightWind"

var _player: Node2D
var _wind_player: AudioStreamPlayer
var _last_speed_t: float = 0.0
var _last_g_ratio: float = 0.0
var _last_g_response: float = 0.0
var _last_volume_db: float = -14.0
var _playback_enabled: bool = true


func _ready() -> void:
	_player = get_node_or_null(player_path) as Node2D
	# Headless runs have no audio output; skip starting the always-on loop there
	# so forced-quit test runs do not leave an active playback resource.
	_playback_enabled = DisplayServer.get_name() != "headless"
	var stream: AudioStream = STREAM_WIND
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(round(wav.get_length() * float(wav.mix_rate)))
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	_wind_player = AudioStreamPlayer.new()
	_wind_player.name = "FlightWindPlayer"
	_wind_player.stream = stream
	_wind_player.bus = _ensure_wind_bus()
	_wind_player.pitch_scale = maxf(wind_pitch_scale, 0.01)
	_wind_player.volume_db = min_volume_db
	add_child(_wind_player)
	queue_update(0.0)


func _process(delta: float) -> void:
	queue_update(delta)


func queue_update(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if not bool(_player.get("alive")):
		if _wind_player.playing:
			_wind_player.stop()
		return
	var speed_kmh := maxf(float(_player.get("speed_kmh")), 0.0)
	var g_now := absf(float(_player.get("current_g")))
	var max_g := maxf(float(_player.get("max_g")), 0.001)
	var ceiling := _speed_ceiling()
	var span := maxf(ceiling - speed_floor_kmh, 0.001)
	_last_speed_t = clampf((speed_kmh - speed_floor_kmh) / span, 0.0, 1.0)
	_last_g_ratio = clampf(g_now / max_g, 0.0, 1.0)
	_last_g_response = pow(_last_g_ratio, g_response_exponent)
	var speed_db := lerpf(min_volume_db, max_volume_db, _last_speed_t)
	var g_amplitude := lerpf(1.0, maxf(full_g_amplitude, 0.001), _last_g_response)
	_last_volume_db = speed_db + linear_to_db(g_amplitude) + linear_to_db(maxf(overall_gain_amplitude, 0.001))
	_wind_player.volume_db = _last_volume_db
	var speed_pitch := lerpf(speed_pitch_min_scale, speed_pitch_max_scale, _last_speed_t)
	var g_pitch := lerpf(1.0, maxf(full_g_pitch_multiplier, 0.01), _last_g_response)
	_wind_player.pitch_scale = maxf(wind_pitch_scale * speed_pitch * g_pitch, 0.01)
	if _playback_enabled and not _wind_player.playing:
		_wind_player.play()


func _speed_ceiling() -> float:
	if speed_ceiling_override_kmh > speed_floor_kmh:
		return speed_ceiling_override_kmh
	var own_ceiling := float(_player.get("ab_top_speed_kmh"))
	if own_ceiling > speed_floor_kmh:
		return own_ceiling
	return maxf(fallback_speed_ceiling_kmh, speed_floor_kmh + 1.0)


func _ensure_wind_bus() -> StringName:
	var index := AudioServer.get_bus_index(WIND_BUS_NAME)
	if index == -1:
		AudioServer.add_bus()
		index = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(index, WIND_BUS_NAME)
		AudioServer.set_bus_send(index, "Master")
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -0.1
		limiter.release = 0.1
		AudioServer.add_bus_effect(index, limiter)
	return StringName(WIND_BUS_NAME)


func get_wind_volume_db() -> float:
	return _last_volume_db


func get_speed_ratio() -> float:
	return _last_speed_t


func get_g_ratio() -> float:
	return _last_g_ratio


func get_g_response() -> float:
	return _last_g_response


func is_wind_playing() -> bool:
	return _wind_player != null and _wind_player.playing


func _exit_tree() -> void:
	# Release the looping stream before the scene is torn down (clean shutdown).
	if _wind_player != null:
		_wind_player.stop()
		_wind_player.stream = null
