# FIELD-WORLD-PLAN FW-23: the current tonemap exposure as the global shader uniform `world_exposure`, so self-luminous
# shaders (render/world/light_sprite.gdshader) cap their on-screen value against the exposure the eye is adapted to
# at this moment, not the one at build time. Registered lazily, like render/shader_clock.gd.
extends RefCounted

## The fixed Day exposure, which every authored on-screen brightness refers to.
const DAY := 0.6

static var last := DAY
## LGT-04: factor applied to light before it is stored (stored_light.gd). An unshaded StandardMaterial3D must use it.
static var stored := 1.0
## Render-space point the eye is adapted to: the vehicle. INF until a world with a changing sky has a view.
static var view_target := Vector3.INF
static var _registered := false


static func register() -> void:
	if _registered:
		return
	RenderingServer.global_shader_parameter_add(&"world_exposure", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, last)
	_registered = true


## LGT-02/03: multiplier for a source far brighter than any screen can show (a lit lens, a flame). It keeps the
## brightness it was authored with for Day, so it never burns out as the eye adapts, and the order between sources stays.
static func day_gain() -> float:
	return DAY / maxf(last, DAY)


## `emission_energy_multiplier` for a lit lens authored with `day_level` at the fixed Day.
static func lens_energy(day_level: float) -> float:
	if day_level <= 0.0:
		return 0.0
	var gain := day_gain()
	if gain == 1.0 or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return day_level * gain
	# Compatibility converts emission from sRGB, which crushes small values, so scale the converted light instead.
	return to_engine(from_engine(day_level) * gain)


## Light that Compatibility makes from an ALBEDO or EMISSION value, and the inverse (engine_srgb.gdshaderinc).
static func from_engine(x: float) -> float:
	return x * (x * (x * 0.305306011 + 0.682171111) + 0.012522878)


static func to_engine(light: float) -> float:
	var s := maxf(1.055 * pow(maxf(light, 0.0), 0.416666667) - 0.055, 0.0)
	for i in 6:
		s -= (from_engine(s) - light) / (s * (s * 0.915918033 + 1.364342222) + 0.012522878)
	return s


static func set_value(exposure: float) -> void:
	register()
	last = exposure
	RenderingServer.global_shader_parameter_set(&"world_exposure", exposure)
