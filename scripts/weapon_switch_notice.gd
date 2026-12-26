extends Control

## Brief battle-area weapon-name confirmation shown when F switches weapons.
## Displays MSL or GUN at the lower-center (below the Target Destroyed line),
## starts opaque white and fades linearly over 0.5 s in total. It freezes while
## paused (inherited process mode) and is not part of UiShake.

@export var weapon_state_path: NodePath
@export var pixel_scale: float = 7.0
@export var duration_s: float = 0.5
@export_range(0.5, 0.98, 0.01) var vertical_fraction: float = 0.83

const GLYPH_H := 5
const CELL_ADVANCE := 6.0
const GLYPHS := {
	"M": ["10001", "11011", "10101", "10001", "10001"],
	"S": ["01111", "10000", "01110", "00001", "11110"],
	"L": ["10000", "10000", "10000", "10000", "11111"],
	"G": ["01110", "10000", "10111", "10001", "01110"],
	"U": ["10001", "10001", "10001", "10001", "01110"],
	"N": ["10001", "11001", "10101", "10011", "10001"],
}

var _weapon_state: Node
var _label: String = ""
var _elapsed: float = 0.0
var _active: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	_weapon_state = get_node_or_null(weapon_state_path)
	if _weapon_state != null and _weapon_state.has_signal("weapon_changed"):
		_weapon_state.connect("weapon_changed", Callable(self, "_on_weapon_changed"))
	else:
		push_warning("WeaponSwitchNotice: weapon state / weapon_changed signal not found")


func _on_weapon_changed(weapon: int) -> void:
	# WeaponSelection.Weapon: 0 = MISSILE, 1 = CANNON.
	_label = "GUN" if weapon == 1 else "MSL"
	_elapsed = 0.0
	_active = true
	visible = true
	set_process(true)
	queue_redraw()


func get_fade_alpha() -> float:
	if not _active:
		return 0.0
	return clampf(1.0 - _elapsed / maxf(duration_s, 0.0001), 0.0, 1.0)


func _process(delta: float) -> void:
	if not _active:
		return
	_elapsed += delta
	if _elapsed >= duration_s:
		_elapsed = duration_s
		_active = false
		visible = false
		set_process(false)
	queue_redraw()


func _draw() -> void:
	if not _active or _label.is_empty():
		return
	var alpha := get_fade_alpha()
	if alpha <= 0.0:
		return
	var color := Color(1.0, 1.0, 1.0, alpha)
	var glyph_height := GLYPH_H * pixel_scale
	var text_width := ((_label.length() * CELL_ADVANCE) - 1.0) * pixel_scale
	var origin := Vector2(
		size.x * 0.5 - text_width * 0.5,
		size.y * vertical_fraction - glyph_height * 0.5
	)
	var cursor_x := origin.x
	for i in range(_label.length()):
		var glyph: Array = GLYPHS.get(_label[i], [])
		for row in range(glyph.size()):
			var bits: String = glyph[row]
			for col in range(bits.length()):
				if bits[col] == "1":
					draw_rect(Rect2(cursor_x + col * pixel_scale, origin.y + row * pixel_scale, pixel_scale, pixel_scale), color)
		cursor_x += CELL_ADVANCE * pixel_scale
