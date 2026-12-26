class_name TouchInputState
extends RefCounted

## Transient held-button state from the on-screen touch controls.
## It is OR-ed with the normal keyboard InputMap actions by the flight and
## weapon loops. TouchControls resets all flags when leaving touch mode, when
## the player dies, or when the game pauses. Never persisted.

static var throttle_up: bool = false
static var throttle_down: bool = false
static var fire_held: bool = false


static func reset() -> void:
	throttle_up = false
	throttle_down = false
	fire_held = false
