## Render-only footprint of the active rotorcraft. XZ centre, rotor radius
## after spreading, strength. No history, particles or extra plant evaluation.
extends RefCounted

const Lake := preload("res://physics/lake_surface.gd")
const Detail := preload("res://render/field_detail_preferences.gd")


static func enabled() -> bool:
	return Detail.ground_detail() == "ultra"


## Terrain includes the bed. Above the basin, use the visible lake's
## wave phase instead. Camera clearance and simulation contacts stay independent.
static func surface_height(environment: RefCounted, x: float, z: float, clock_s: float) -> float:
	var lake: Dictionary = environment.lake
	if not lake.is_empty():
		var shore := Lake.shore_distance_validated(lake, -z, x)
		if shore >= 0.0:
			return -Lake.contact_height_down_validated(lake, PackedFloat64Array([-z, x]), clock_s, shore)
	return float(environment.ground(-z, x)[0])


## The accepted main-rotor inflow is signed. Reverse it together with the
## shaft in inverted flight. A spinning, unloaded disc should leave no mark.
static func helicopter(position: Vector3, body: Basis, main: Dictionary,
		rotor: Dictionary, ground: Callable, relative_air: Vector3) -> Vector4:
	var radius := float(main.rotor_radius_m)
	var inflow := float(rotor.induced_mps)
	var tip := absf(float(rotor.omega_rad_s)) * radius
	var strength := smoothstep(0.5, 4.8, absf(inflow)) * smoothstep(8.0, 48.0, tip)
	if strength <= 0.0:
		return Vector4.ZERO
	var hub := position + body * Vector3(main.hub_y_m, -main.hub_z_m, -main.hub_x_m)
	var normal := Vector3(sin(rotor.b1), cos(rotor.a1) * cos(rotor.b1), sin(rotor.a1)).normalized()
	return _footprint(hub, body * normal * signf(inflow), radius, strength, ground,
		relative_air, maxf(2.0 * absf(inflow), 2.0))


## Merge the four discs by swept area, biasing the centre toward the
## working motors. The hover-speed ratio is a visual load estimate.
static func quad(pose: Transform3D, rotors: Array, telemetry: Dictionary, hover_speed: float,
		ground: Callable, relative_air: Vector3) -> Vector4:
	var speeds: PackedFloat64Array = telemetry.get("rotor_speed_rad_s", PackedFloat64Array())
	if speeds.size() != 4 or rotors.size() != 4 or hover_speed <= 0.0:
		return Vector4.ZERO
	var health: PackedFloat64Array = telemetry.get("rotor_health", PackedFloat64Array())
	var weighted_hub := Vector3.ZERO
	var area := 0.0
	var total := 0.0
	for i in 4:
		var rotor: Dictionary = rotors[i]
		var frd: PackedFloat64Array = rotor.hub_frd
		var speed := speeds[i] / hover_speed
		var load_factor := speed * speed * (clampf(health[i], 0.0, 1.0) if health.size() == 4 else 1.0)
		weighted_hub += Vector3(frd[1], -frd[2], -frd[0]) * load_factor
		total += load_factor
		area += 0.25 * float(rotor.diameter_m) * float(rotor.diameter_m)
	if total <= 0.16:
		return Vector4.ZERO
	return _footprint(pose * (weighted_hub / total), pose.basis.y, sqrt(area),
		smoothstep(0.16, 4.5, total), ground, relative_air, 8.0)


## Artistic falloff in rotor radii. Tilt projects the jet away from the
## mast. Forward flight and crosswind sweep it back during its descent.
static func _footprint(hub: Vector3, axis: Vector3, radius: float, strength: float,
		ground: Callable, relative_air: Vector3, jet_speed: float) -> Vector4:
	if axis.y <= 0.35 or radius <= 0.0 or not is_finite(radius) or not hub.is_finite() or not axis.is_finite() \
			or not relative_air.is_finite() or not is_finite(strength):
		return Vector4.ZERO
	var height := hub.y - float(ground.call(hub.x, hub.z))
	var travel := height / axis.y
	if not is_finite(travel) or travel < 0.0 or travel >= 5.0 * radius:
		return Vector4.ZERO
	var flow := Vector2(relative_air.x, relative_air.z) / jet_speed
	var weight := strength * smoothstep(0.35, 0.85, axis.y) * (1.0 - smoothstep(0.55, 5.0, travel / radius))
	weight /= 1.0 + 0.38 * flow.length_squared()
	var drift := Vector2(axis.x, axis.z) + flow.limit_length(2.0)
	var centre := Vector2(hub.x, hub.z) - travel * drift
	return Vector4(centre.x, centre.y, radius + 0.28 * travel, weight)
