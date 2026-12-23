# FIELD-WORLD-PLAN FW-23: the current tonemap exposure as the global shader uniform `world_exposure`, so self-luminous
# shaders (render/world/light_sprite.gdshader) cap their on-screen value against the exposure the eye is adapted to
# at this moment, not the one at build time. Registered lazily, like render/shader_clock.gd.
extends RefCounted

## The fixed Day exposure, which every authored on-screen brightness refers to.
const DAY := 0.6
const DAY_ENERGY := &"day_emission_energy"

static var last := DAY
## LGT-04: factor applied to light before it is stored (stored_light.gd). An unshaded StandardMaterial3D must use it.
static var stored := 1.0
## Render-space point the eye is adapted to: the vehicle. INF until a world with a changing sky has a view.
static var view_target := Vector3.INF
static var _registered := false
## LGT-17: imported emissive materials that no light rig drives, as [weakref, authored energy, is a lift].
static var _steady: Array[Array] = []
static var _steady_exposure := DAY


static func register() -> void:
	if _registered:
		return
	# project.godot declares it, but an exported headless build can start without it (field_detail_preferences.gd).
	var present := RenderingServer.global_shader_parameter_get_list().has(&"world_exposure") if DisplayServer.get_name() == "headless" \
		else ProjectSettings.has_setting("shader_globals/world_exposure")
	if not present:
		RenderingServer.global_shader_parameter_add(&"world_exposure", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, last)
	_registered = true


## LGT-02/03: multiplier for a source far brighter than any screen can show (a lit lens, a flame). It keeps the
## brightness it was authored with for Day, so it never burns out as the eye adapts, and the order between sources stays.
static func day_gain() -> float:
	return DAY / maxf(last, DAY)


## `emission_energy_multiplier` for a lit lens authored with `day_level` at the fixed Day.
static func lens_energy(day_level: float, power := 1) -> float:
	if day_level <= 0.0:
		return 0.0
	var gain := pow(day_gain(), power)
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
	if exposure != _steady_exposure:
		_steady_exposure = exposure
		_steady = _steady.filter(_apply_steady)


## LGT-17: keep a private material's glow at its authored Day brightness on the screen from now on. A `lift` only keeps
## the material readable by day and leaves with the daylight. The shader forms are in steady_glow.gdshaderinc.
static func hold_glow(material: BaseMaterial3D, lift := false) -> void:
	material.set_meta(DAY_ENERGY, day_energy(material))
	var entry := [weakref(material), day_energy(material), lift]
	_steady.append(entry)
	_apply_steady(entry)


## The energy a material was authored with, also for a copy of one that is already held.
static func day_energy(material: BaseMaterial3D) -> float:
	return material.get_meta(DAY_ENERGY, material.emission_energy_multiplier)


static func _apply_steady(entry: Array) -> bool:
	var material: BaseMaterial3D = entry[0].get_ref()
	if material != null:
		material.emission_energy_multiplier = lens_energy(entry[1], 2 if entry[2] else 1)
	return material != null
