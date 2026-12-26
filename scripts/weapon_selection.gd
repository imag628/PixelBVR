extends Node

## Player weapon selection. F cycles between the active-radar missile and the
## fixed forward cannon. Space is handled by the individual weapon managers.

signal weapon_changed(weapon: int)

enum Weapon { MISSILE, CANNON }

var selected_weapon: int = Weapon.MISSILE


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.is_action_pressed("switch_weapon"):
		get_viewport().set_input_as_handled()
		toggle_weapon()


func _is_key(event: InputEventKey, keycode: int) -> bool:
	return event.keycode == keycode or event.physical_keycode == keycode


func toggle_weapon() -> void:
	selected_weapon = Weapon.CANNON if selected_weapon == Weapon.MISSILE else Weapon.MISSILE
	weapon_changed.emit(selected_weapon)


func get_selected_weapon() -> int:
	return selected_weapon


func is_missile_selected() -> bool:
	return selected_weapon == Weapon.MISSILE


func is_cannon_selected() -> bool:
	return selected_weapon == Weapon.CANNON
