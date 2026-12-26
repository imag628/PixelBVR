extends Node

## Lightweight black-frame/hitch diagnostic. It never changes gameplay.
## Appends to one small log under user://hitch_diag.log (restarts keep history
## until it grows past 64 KiB):
##   SLOW_FRAME - the game's main loop actually stalled (gap > 80 ms)
##   FOCUS      - the game window gained/lost focus
##   WINDOW     - window size/mode/position changed
## If the screen goes black for a moment but none of these appear together
## with it, the game loop kept rendering and the blank was external to it
## (display/compositor/remote-desktop/driver overlay).
## On Windows user:// is %APPDATA%/Godot/app_userdata/PixelBVR/.

const LOG_PATH := "user://hitch_diag.log"
const SLOW_FRAME_MS := 80.0
const MAX_LOG_LINES := 300
const MAX_LOG_BYTES := 65536

var _log: FileAccess
var _lines: int = 0
var _last_usec: int = 0
var _last_focus: bool = true
var _last_window_size: Vector2i = Vector2i.ZERO
var _last_window_mode: int = 0
var _last_window_position: Vector2i = Vector2i.ZERO
var _slow_count: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var existing_size := 0
	if FileAccess.file_exists(LOG_PATH):
		var probe := FileAccess.open(LOG_PATH, FileAccess.READ)
		if probe != null:
			existing_size = int(probe.get_length())
			probe = null
	if existing_size > 0 and existing_size < MAX_LOG_BYTES:
		_log = FileAccess.open(LOG_PATH, FileAccess.READ_WRITE)
		if _log != null:
			_log.seek_end()
	else:
		_log = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	_append("----")
	_append("START engine=%s os=%s display=%s gpu=%s / %s" % [
		str(Engine.get_version_info().get("string", "?")),
		OS.get_name(),
		DisplayServer.get_name(),
		RenderingServer.get_video_adapter_vendor(),
		RenderingServer.get_video_adapter_name(),
	])
	var window := get_window()
	_last_focus = DisplayServer.window_is_focused()
	_last_window_size = window.size
	_last_window_mode = window.mode
	_last_window_position = window.position
	_last_usec = Time.get_ticks_usec()
	_append("STATE focus=%s size=%s mode=%s pos=%s" % [
		str(_last_focus), str(_last_window_size), str(_last_window_mode), str(_last_window_position)
	])


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var gap_ms := float(now - _last_usec) / 1000.0
	_last_usec = now
	if gap_ms > SLOW_FRAME_MS and _slow_count < 120:
		_slow_count += 1
		_append("SLOW_FRAME gap_ms=%.1f fps=%.1f time_scale=%.2f" % [
			gap_ms, float(Engine.get_frames_per_second()), Engine.time_scale
		])
	var focus := DisplayServer.window_is_focused()
	if focus != _last_focus:
		_last_focus = focus
		_append("FOCUS focused=%s" % str(focus))
	var window := get_window()
	if window.size != _last_window_size or window.mode != _last_window_mode or window.position != _last_window_position:
		_last_window_size = window.size
		_last_window_mode = window.mode
		_last_window_position = window.position
		_append("WINDOW size=%s mode=%s pos=%s" % [
			str(_last_window_size), str(_last_window_mode), str(_last_window_position)
		])
	if _log != null:
		_log.flush()


func _append(line: String) -> void:
	if _log == null or _lines >= MAX_LOG_LINES:
		return
	_lines += 1
	_log.store_line("%s %s" % [Time.get_time_string_from_system(), line])


func _exit_tree() -> void:
	if _log != null:
		_log.flush()
		_log = null
