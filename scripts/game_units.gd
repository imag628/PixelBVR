class_name GameUnits
extends RefCounted

## Gameplay distance convention: 100 world pixels = 1 kilometre.
## The full battle map is 100 x 100 km (10,000 x 10,000 world pixels).
## At that scale the 29 x 43 px player sprite is deliberately oversized
## (about 290 x 430 m); it exists for readability, not literal aircraft scale.
const PIXELS_PER_KM: float = 100.0
const MAP_SIZE_KM: Vector2 = Vector2(100.0, 100.0)
const MAP_SIZE: Vector2 = Vector2(10000.0, 10000.0)
const MAP_CENTER: Vector2 = Vector2(5000.0, 5000.0)
const BOUNDARY_BAND_KM: float = 4.0
const DUST_SPACING_KM: float = 1.0


static func km_to_world_pixels(km: float) -> float:
	return km * PIXELS_PER_KM
