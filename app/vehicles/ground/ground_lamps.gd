## Render-only optics shared by ground vehicles. Positions are in vehicle metres.
extends RefCounted

const Exposure := preload("res://render/world/exposure.gd")
const LampTable := preload("res://render/lighting/lamp_table.gd")

## LGT-02: one scene unit is 100,000 lx, so a light's energy is its candela divided by this (docs/LIGHTING.md).
const CANDELA_PER_UNIT := 100_000.0
## Peak intensities in candela, from data/lighting/lamps.json with their sources. Visual estimates: no datasheet for a
## complete RC truck lamp was found. LED sheets bound them: a 5 mm white LED gives 2-12 cd at 55 deg or 28-65 cd at
## 15 deg, a 5 mm red one 4-7 cd at 30 deg (Cree C513A, C503).
static var HEAD_CD := LampTable.lamp("truck_head").candela()
static var ROOF_BAR_CD := LampTable.lamp("truck_roof_bar").candela()
static var STOP_CD := LampTable.lamp("truck_stop").candela()
static var TAIL_CD := LampTable.lamp("truck_tail").candela()
static var REVERSE_CD := LampTable.lamp("truck_reverse").candela()
static var NEON_CD := LampTable.lamp("truck_neon").candela()
## A lit lens is brighter than any screen can show, so it keeps its daylight level on screen at every exposure.
## The order of brightness between lenses therefore never changes. Lamps that light a surface have no such limit.
const DAY_EXPOSURE := Exposure.DAY
const LENS_STEP := 0.02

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
	LampTable.lamp("truck_head").apply_falloff(light)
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


## Compatibility and Mobile light one mesh with at most eight spots, and drop the rest without a warning. Beside the
## field floods, a truck with five spots lost a headlight to its own faint tail pool. The lens still glows without it.
static func tail_pool_fits() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


static func energy(candela: float) -> float:
	return candela / CANDELA_PER_UNIT


## Multiplier for a lens authored for the fixed Day.
static func lens_gain() -> float:
	return Exposure.day_gain()


static func lens_energy(day_level: float) -> float:
	return Exposure.lens_energy(day_level)


## Adaptation moves a little every frame. Below this step a lens keeps its current material values.
static func lens_moved(from: float, to: float) -> bool:
	return absf(log(maxf(to, 1e-9) / maxf(from, 1e-9))) > LENS_STEP


static func power(light: Light3D, energy: float) -> void:
	# is_equal_approx() tolerates 0.00001, which is a whole 1 cd lamp here, so compare in proportion.
	if absf(light.light_energy - energy) > 0.0001 * maxf(light.light_energy, energy):
		light.light_energy = energy
	if light.visible != (energy > 0.0):
		light.visible = energy > 0.0


static func braking(controls: Dictionary) -> bool:
	var value: Variant = controls.get("brake", 0.0)
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(value)) and float(value) >= 0.08
