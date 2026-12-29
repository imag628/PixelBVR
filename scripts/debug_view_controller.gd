extends Node

## Debug-only camera cycler.
##
## Attached by MatchController for a single battle world, or by PvpMatch for the
## shared-world split-screen PvP views. It only retargets cameras; it never
## changes flight input, aircraft ownership, weapons, radar or match state.
## Each view is an Array with one entry per camera: an aircraft index, or -1
## for the whole-map overview.

const FULL_MAP_MARGIN_FRACTION := 0.04
const DEBUG_VIEW_KEY := KEY_V
const DEBUG_OVERLAY_SCRIPT := preload("res://scripts/debug_view_overlay.gd")

var _cameras: Array[Camera2D] = []
var _aircraft: Array[Node2D] = []
var _views: Array = []
var _labels: Array[String] = []
var _overlay_layers: Array[CanvasLayer] = []
var _view_index: int = 0
var _configured: bool = false
var _was_debug_enabled: bool = false


func setup(cameras: Array, aircraft: Array, views: Array, labels: Array = []) -> void:
	_cameras.clear()
	for cam in cameras:
		if cam is Camera2D:
			_cameras.append(cam)
	_aircraft.clear()
	for plane in aircraft:
		if plane is Node2D:
			_aircraft.append(plane)
	_views = views.duplicate(true)
	_labels.clear()
	for index in range(_aircraft.size()):
		if index < labels.size():
			_labels.append(str(labels[index]))
		else:
			_labels.append(str(_aircraft[index].name))
	_view_index = 0
	_configured = not _cameras.is_empty() and not _views.is_empty()
	_was_debug_enabled = GameSettings.debug_mode
	if _configured and _was_debug_enabled:
		_build_overlays()
		_apply_current_view()
	set_process(true)
	set_process_unhandled_input(true)


func _exit_tree() -> void:
	for layer in _overlay_layers:
		if layer != null and is_instance_valid(layer):
			layer.queue_free()
	_overlay_layers.clear()


func _build_overlays() -> void:
	for cam in _cameras:
		var viewport := cam.get_viewport()
		if viewport == null:
			continue
		var layer := CanvasLayer.new()
		layer.name = "DebugViewOverlayLayer"
		layer.layer = 50
		viewport.add_child(layer)
		var overlay := DEBUG_OVERLAY_SCRIPT.new()
		overlay.name = "DebugViewOverlay"
		overlay.set("camera", cam)
		overlay.set("controller", self)
		layer.add_child(overlay)
		_overlay_layers.append(layer)


func _process(_delta: float) -> void:
	if not _configured:
		return
	if not GameSettings.debug_mode:
		if _was_debug_enabled:
			_restore_defaults()
			_was_debug_enabled = false
		return
	if not _was_debug_enabled:
		_was_debug_enabled = true
		_view_index = 0
		_apply_current_view()
	elif not _view_valid(_view_index):
		# The aircraft being watched was destroyed. Move to the next valid
		# view; if none exists the whole-map overview is always valid.
		cycle_view()
	for layer in _overlay_layers:
		if layer != null and is_instance_valid(layer):
			layer.visible = GameSettings.debug_mode


func _unhandled_input(event: InputEvent) -> void:
	if not _configured or not GameSettings.debug_mode:
		return
	if get_tree() == null or get_tree().paused:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if key_event.keycode == DEBUG_VIEW_KEY or key_event.physical_keycode == DEBUG_VIEW_KEY:
			get_viewport().set_input_as_handled()
			cycle_view()


func cycle_view() -> void:
	if not _configured or _views.is_empty():
		return
	var start := _view_index
	for offset in range(1, _views.size() + 1):
		var candidate := (start + offset) % _views.size()
		if _view_valid(candidate):
			_view_index = candidate
			_apply_current_view()
			return


func get_view_index() -> int:
	return _view_index


func get_view_count() -> int:
	return _views.size()


func get_view_label() -> String:
	if not _configured or _views.is_empty() or _view_index < 0 or _view_index >= _views.size():
		return ""
	var view: Array = _views[_view_index]
	var names: Array[String] = []
	for camera_index in range(mini(view.size(), _cameras.size())):
		var target_index := int(view[camera_index])
		if target_index < 0:
			return Loc.tr_display("全图")
		var label := Loc.tr_display(_label_for(target_index))
		if not names.has(label):
			names.append(label)
	return " / ".join(names)


func is_map_view() -> bool:
	if not _configured or _views.is_empty() or _view_index < 0 or _view_index >= _views.size():
		return false
	var view: Array = _views[_view_index]
	return not view.is_empty() and int(view[0]) < 0


func is_debug_active() -> bool:
	return _configured and _was_debug_enabled


func get_aircraft_nodes() -> Array[Node2D]:
	return _aircraft


func get_aircraft_labels() -> Array[String]:
	return _labels


func _label_for(target_index: int) -> String:
	if target_index >= 0 and target_index < _labels.size():
		return _labels[target_index]
	return "?"


func _view_valid(index: int) -> bool:
	if index < 0 or index >= _views.size():
		return false
	var view: Array = _views[index]
	for camera_index in range(_cameras.size()):
		var target_index := int(view[camera_index]) if camera_index < view.size() else -1
		if target_index < 0:
			continue
		if target_index >= _aircraft.size():
			return false
		var plane := _aircraft[target_index]
		if plane == null or not is_instance_valid(plane) or not bool(plane.get("alive")):
			return false
	return true


func _apply_current_view() -> void:
	if not _configured:
		return
	var view: Array = _views[_view_index]
	for camera_index in range(_cameras.size()):
		var cam := _cameras[camera_index]
		if cam == null or not is_instance_valid(cam):
			continue
		var target_index := int(view[camera_index]) if camera_index < view.size() else -1
		if target_index < 0:
			var viewport_size: Vector2 = Vector2(cam.get_viewport().get_visible_rect().size)
			var map_size: Vector2 = GameUnits.MAP_SIZE
			var fit := minf(viewport_size.x / map_size.x, viewport_size.y / map_size.y)
			fit *= 1.0 - FULL_MAP_MARGIN_FRACTION * 2.0
			cam.call("debug_overview", GameUnits.MAP_CENTER, fit)
		elif target_index < _aircraft.size():
			var plane := _aircraft[target_index]
			if plane != null and is_instance_valid(plane):
				cam.call("debug_follow", plane)


func _restore_defaults() -> void:
	for cam in _cameras:
		if cam != null and is_instance_valid(cam) and cam.has_method("restore_default_view"):
			cam.call("restore_default_view")
	_view_index = 0
