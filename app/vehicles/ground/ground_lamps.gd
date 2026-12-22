## Render-only optics shared by ground vehicles. Positions are in vehicle metres.
extends RefCounted

# Keep the same deep red pigment at both intensities. Braking is independent of the switch.
const STOP_RED := Color(1.0, 0.025, 0.012)


static func tail_energy(brake: bool, heads: bool) -> float:
	return 2.1 if brake else 0.64 if heads else 0.0


static func spot(parent: Node3D, label: String, aperture: Vector3, direction: Vector3,
		tint: Color, range_m: float, angle: float, fade_begin: float, fade_length: float) -> SpotLight3D:
	var light := SpotLight3D.new()
	light.name = label
	light.position = aperture
	light.basis = Basis.looking_at(direction.normalized(), Vector3.FORWARD if direction == Vector3.DOWN else Vector3.UP)
	light.light_color = tint
	light.visible = false
	light.light_energy = 0.0
	light.light_specular = 0.35
	light.light_indirect_energy = 0.0
	light.light_volumetric_fog_energy = 0.0
	light.light_bake_mode = Light3D.BAKE_DISABLED
	light.shadow_enabled = false
	light.spot_range = range_m
	light.spot_angle = angle
	light.spot_attenuation = 1.15
	light.spot_angle_attenuation = 1.6
	light.distance_fade_enabled = true
	light.distance_fade_begin = fade_begin
	light.distance_fade_length = fade_length
	parent.add_child(light)
	return light


static func low_beam(parent: Node3D, label: String, aperture: Vector3, tint: Color, range_m: float) -> SpotLight3D:
	# Aim each lamp slightly outboard. The cones overlap ahead of the bumper
	# and the centre rays meet level ground about eight lamp heights ahead.
	var aim := Vector3(signf(aperture.x) * 0.055, -0.125, -1.0)
	return spot(parent, label, aperture, aim, tint, range_m, 26.0, 18.0, 8.0)


static func power(light: Light3D, energy: float) -> void:
	if not is_equal_approx(light.light_energy, energy):
		light.light_energy = energy
	if light.visible != (energy > 0.0):
		light.visible = energy > 0.0


static func braking(controls: Dictionary) -> bool:
	var value: Variant = controls.get("brake", 0.0)
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(value)) and float(value) >= 0.08
