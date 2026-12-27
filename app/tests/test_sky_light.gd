## LGT-22, LGT-21: natural light. The fill is the light of the drawn sky, and the sun is in proportion to it. Checks the
## closed forms against a direct sum over the sky, the balance at every hour and card, and that Off changes nothing.
## Run: godot --headless --path . --script res://tests/test_sky_light.gd
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const SkyLight := preload("res://render/world/sky_light.gd")
const SkyMirror := preload("res://render/sun/sky_mirror.gd")
const SkyState := preload("res://render/world/sky_state.gd")
const LUMA := Vector3(0.2126, 0.7152, 0.0722)
const LUX := 100000.0

var _checks := 0
var _failures := 0


func _initialize() -> void:
	SkyLight.enabled = false
	var before := _values(45.0)
	SkyLight.enabled = true
	_check("RT directional fill is opt-in on Forward+",
		SkyLight._directional(true, true, "forward_plus", true)
		and not SkyLight._directional(true, true, "forward_plus", false)
		and not SkyLight._directional(true, true, "mobile", true)
		and not SkyLight._directional(false, true, "gl_compatibility", true))
	_check("ordinary renderers keep their existing fill",
		SkyLight._directional(true, false, "forward_plus", false)
		and SkyLight._directional(true, false, "mobile", false)
		and not SkyLight._directional(false, false, "gl_compatibility", true))
	_closed_forms()
	_balance()
	_cards()
	_decks()
	_surfaces()
	SkyLight.enabled = false
	_check("Off gives the calibrated values back", _values(45.0) == before)
	print("Sky light: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


## The fill without clouds, against a sum over the mirror of the sky shader. Fixed Day has the glow around the sun,
## Field World times have the horizon glows.
func _closed_forms() -> void:
	for sun: float in [NAN, 45.0, 10.0, 1.0, -4.0, -8.0]:
		Atmosphere.state = {} if is_nan(sun) else _sky(sun)
		var mat := Atmosphere.sky_material()
		var sum := Vector3.ZERO
		for i in 40:
			var y := (i + 0.5) / 40.0
			var ring := sqrt(1.0 - y * y)
			for j in 48:
				var az := TAU * j / 48.0
				sum += SkyMirror.background_radiance(mat, Vector3(ring * cos(az), y, ring * sin(az))) * (2.0 * y / 1920.0)
		var glows: Array = []
		if not is_nan(sun):
			var now := Atmosphere.state
			glows = [[now.lobe_lin, now.lobe_k, now.lobe_height], [now.sky_lobe2_lin, now.sky_lobe2_k, now.sky_lobe2_height]]
		var fill := SkyLight.clear_sky(mat.get_shader_parameter("zenith_lin"), mat.get_shader_parameter("haze_lin"), glows)
		if is_nan(sun):
			fill += Atmosphere.sun_linear() * (Atmosphere.sun_scatter() * SkyLight.scatter_share(Atmosphere.sun_direction()))
		_check("the fill is the drawn sky, sun %s" % ("fixed" if is_nan(sun) else str(sun)), absf(fill.dot(LUMA) / sum.dot(LUMA) - 1.0) < 0.04,
			"%.3f" % (fill.dot(LUMA) / sum.dot(LUMA)))
	Atmosphere.state = {}


func _balance() -> void:
	SkyLight.enabled = false
	var old := _sky(45.0)
	SkyLight.enabled = true
	var now := _sky(45.0)
	var total := float(now.meter_direct) + float(now.meter_fill)
	_check("the total at 45 degrees is the calibrated one", absf(total / (float(old.meter_direct) + float(old.meter_fill)) - 1.0) < 0.01, "%.3f" % total)
	_check("lit ground is four to five times shaded ground", total / float(now.meter_fill) > 4.0 and total / float(now.meter_fill) < 5.0, "%.2f" % (total / float(now.meter_fill)))
	_check("clear noon has about 25,000 lx of sky light", absf(float(now.meter_fill) * LUX - 25000.0) < 4000.0, str(float(now.meter_fill) * LUX))
	var fixed := Atmosphere.natural_fill()
	_check("fixed Day has the same fill", absf(fixed.dot(LUMA) / float(now.meter_fill) - 1.0) < 0.15, "%.3f" % (fixed.dot(LUMA) / float(now.meter_fill)))
	var last := INF
	for i in 160:
		var state := _sky(60.0 - i * 0.5)
		var light := float(state.meter_direct) + float(state.meter_fill)
		_checks += 1
		if light > last * 1.0001:
			_failures += 1
			printerr("FAIL light grows as the sun sinks at %.1f" % (60.0 - i * 0.5))
		last = light
	_check("starlight is left on a moonless night", last * LUX > 0.0015 and last * LUX < 0.003, str(last * LUX))
	var dusk: Vector3 = _sky(-6.0).ambient_lin
	_check("blue hour light is blue", dusk.z > dusk.x * 1.5)


## The meter must use the fill that each card draws.
func _cards() -> void:
	for id: String in SkyConfig.EXPECTED_PRESET_IDS:
		Atmosphere.configure_appearance(SkyConfig.for_preset(id))
		for sun: float in [45.0, 6.0, -4.0, -30.0]:
			var now := _sky(sun)
			var env := _environment(now)
			var c := env.ambient_light_color.srgb_to_linear()
			var drawn := Vector3(c.r, c.g, c.b).dot(LUMA) * env.ambient_light_energy
			var metered := float(now.meter_fill) * float(Atmosphere.card_light(now).fill)
			_check("%s, sun %s: the meter sees the fill" % [id, sun], absf(drawn / metered - 1.0) < 0.01, "%s %s" % [drawn, metered])
	Atmosphere.configure_appearance(SkyConfig.for_preset("classic"))


## LGT-23: a closed deck stops the sun and its shadow. An open one leaves both to the shadows it draws on the ground.
func _decks() -> void:
	var day := Atmosphere.fixed_exposure()
	_check("the calibrated Day keeps its exposure", is_equal_approx(day, 0.6), str(day))
	for id: String in SkyConfig.EXPECTED_PRESET_IDS:
		Atmosphere.configure_appearance(SkyConfig.for_preset(id))
		var now := _sky(45.0)
		var card := Atmosphere.card_light(now)
		var direct := float(now.meter_direct) * float(card.sun)
		var fill := float(now.meter_fill) * float(card.fill)
		var ratio := (direct + fill) / fill
		if id in ["overcast", "prestorm", "electrical_storm"]:
			_check("%s: hardly any sun" % id, ratio < 1.15, "%.2f" % ratio)
			_check("%s: no firm shadow" % id, Atmosphere.shadow_strength() < 0.1, "%.2f" % Atmosphere.shadow_strength())
			_check("%s: the eye opens on fixed Day" % id, Atmosphere.fixed_exposure() > day * 1.2, "%.2f" % Atmosphere.fixed_exposure())
			var shown := (direct + fill) * Atmosphere.fixed_exposure()
			_check("%s: still darker than a clear day" % id, shown < 0.7 * day * 1.18, "%.2f" % shown)
		else:
			_check("%s: light and shade differ clearly" % id, ratio > 3.2 and ratio < 6.5, "%.2f" % ratio)
			_check("%s: a full shadow" % id, Atmosphere.shadow_strength() > 0.9, "%.2f" % Atmosphere.shadow_strength())
	Atmosphere.configure_appearance(SkyConfig.for_preset("classic"))


## Surfaces get the new sun. Haze keeps its old glow.
func _surfaces() -> void:
	Atmosphere.state = _sky(20.0)
	var lit := Atmosphere.light_energy()
	var haze := Atmosphere.sun_linear() * Atmosphere.sun_scatter()
	Atmosphere.state = {}
	var fixed_haze := Atmosphere.sun_linear() * Atmosphere.sun_scatter()
	SkyLight.enabled = false
	_check("fixed haze keeps its glow", fixed_haze.is_equal_approx(Atmosphere.sun_linear() * Atmosphere.sun_scatter()))
	Atmosphere.state = _sky(20.0)
	_check("the sun on surfaces has its gain", absf(lit / Atmosphere.light_energy() - SkyLight.SUN_GAIN) < 1e-6)
	_check("the haze of the hour keeps its glow", haze.is_equal_approx(Atmosphere.sun_linear() * Atmosphere.sun_scatter()))
	Atmosphere.state = {}
	SkyLight.enabled = true


func _values(sun: float) -> Array:
	Atmosphere.state = _sky(sun)
	var env := Atmosphere.environment()
	var out := [Atmosphere.light_energy(), env.ambient_light_color, env.ambient_light_source, env.fog_sun_scatter,
		Atmosphere.state.exposure, Atmosphere.sky_ambient_linear(), env.sky.sky_material.get_shader_parameter("field_hemisphere")]
	Atmosphere.state = {}
	return out


static func _environment(now: Dictionary) -> Environment:
	Atmosphere.state = now
	var env := Atmosphere.environment()
	Atmosphere.state = {}
	return env


static func _sky(sun_deg: float) -> Dictionary:
	return SkyState.state({sun = {azimuth_deg = 225.0, elevation_deg = sun_deg}, lst_deg = 0.0,
		moon = {azimuth_deg = 0.0, elevation_deg = -30.0, illuminated = 0.0, phase_angle_deg = 180.0}})


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])
