extends Node2D

## Radar search-cone logic only.
##
## Search volume defaults to 50 km radius and +/-60 degrees around the nose,
## but aircraft JSON may set half-angle 1..180 degrees (above 90 covers
## rearward directions; 180 is all-around). There is no sweeping animation.
## This script exposes the pure geometric search-cone test.
##
## The aircraft is a point mass: this node sits at the PlayerFighter origin
## (the same point used for movement, collision and detection), inherits its
## heading, and never uses the sprite's visible size or nose pixel as origin.
## The on-screen 2 km boundary dashes are a separate screen-space UI overlay
## (scripts/radar_range_indicator.gd), so they do not scale with camera zoom.

@export_range(1.0, 200.0, 0.5, "or_greater") var search_range_km: float = 50.0
@export_range(1.0, 180.0, 0.5) var search_half_angle_deg: float = 60.0
## Multi-target radar tracking-quality gate endpoints (km/h, q=1 / no chaff).
## Distance curve: 1 km -> required_dv_min_kmh, search_range_km -> max.
@export var required_dv_min_kmh: float = 20.0
@export var required_dv_max_kmh: float = 300.0
## Multi-target level timer: continuous margin>=0 to reach level 2, and
## continuous margin<0 before dropping tracked status.
@export var track_seconds: float = 2.0
@export var drop_seconds: float = 3.0

const ANGLE_EPSILON_RAD := 0.0001


## Load per-aircraft radar fields: only search distance and half-angle are
## configurable. Lock tolerance and GHOST timing remain global rules.
func apply_config(config: Dictionary) -> void:
	if config.is_empty():
		return
	search_range_km = clampf(float(config.get("search_range_km", search_range_km)), 1.0, 200.0)
	search_half_angle_deg = clampf(float(config.get("search_half_angle_deg", search_half_angle_deg)), 1.0, 180.0)
	required_dv_min_kmh = maxf(float(config.get("required_dv_min_kmh", required_dv_min_kmh)), 0.0)
	required_dv_max_kmh = maxf(float(config.get("required_dv_max_kmh", required_dv_max_kmh)), required_dv_min_kmh)
	track_seconds = maxf(float(config.get("track_seconds", track_seconds)), 0.001)
	drop_seconds = maxf(float(config.get("drop_seconds", drop_seconds)), 0.001)


## Pure geometry for the future target/lock code: is this world-space point in
## the 50 km / +/-60 degree search cone? No target, alert or lock display yet.
func is_point_in_search_cone(world_point: Vector2) -> bool:
	var local_point := to_local(world_point)
	var distance := local_point.length()
	if distance > GameUnits.km_to_world_pixels(search_range_km):
		return false
	if is_zero_approx(distance):
		return true
	var angle := absf(Vector2.UP.angle_to(local_point / distance))
	return angle <= deg_to_rad(search_half_angle_deg) + ANGLE_EPSILON_RAD
