## LGT-34: the last sunlight on ridges and high clouds, and the shadow of the Earth opposite the sun
## (render/world/twilight.gd). Numbers only; tests/capture_lighting.gd --subjects=air shows the pictures.
##   godot --headless --path app --script res://tests/test_twilight.gd
extends SceneTree

const Twilight := preload("res://render/world/twilight.gd")
const SkyState := preload("res://render/world/sky_state.gd")
const SkyLight := preload("res://render/world/sky_light.gd")
const Ephemeris := preload("res://render/world/ephemeris.gd")
const Conditions := preload("res://render/world/conditions.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const World := preload("res://render/world/world.gd")

var _checks := 0
var _failures := 0


func _check(what: String, ok: bool, detail: Variant = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", what, " ", detail)


func _initialize() -> void:
	SkyLight.enabled = true
	_shadow_of_the_earth()
	_height()
	_summits()
	_off()
	_tower()
	_no_jump()
	print("twilight: %d checks, %d failed" % [_checks, _failures])
	quit(mini(_failures, 1))


## A sky with the sun at `elevation` in the west, without a moon.
static func _state(elevation: float) -> Dictionary:
	return SkyState.state({sun = {azimuth_deg = 270.0, elevation_deg = elevation}, lst_deg = 0.0,
		moon = {azimuth_deg = 0.0, elevation_deg = -40.0, phase_angle_deg = 170.0, illuminated = 0.01}})


static func _red(light: Vector3) -> float:
	return light.x / maxf(light.z, 1.0e-9)


func _shadow_of_the_earth() -> void:
	var before := -1.0
	for down: float in [0.0, 1.0, 2.0, 3.0, 4.0, 5.0]:
		var shadow := Twilight.shadow(_state(-down), 0.0)
		_check("the edge rises as the sun sinks (%s)" % down, shadow.z > before)
		_check("toward the sun, on the ground plane (%s)" % down, Vector2(shadow.x, shadow.y).is_equal_approx(Vector2(-1.0, 0.0)))
		before = shadow.z
	# research/dynamic-lighting/twilight_arch.py: where the model's red reaches half its strength.
	for pair: Array in [[1.0, 2.3], [2.0, 4.0], [3.0, 7.0], [4.0, 10.0], [5.0, 14.5]]:
		_check("the edge follows the model, %s down" % pair[0], absf(Twilight.shadow_edge_deg(-pair[0]) - pair[1]) < 0.9)
	_check("clear at its best", Twilight.shadow(_state(-3.0), 0.0).w > 0.99)
	_check("hidden by a closed deck", Twilight.shadow(_state(-3.0), 1.0).w == 0.0)
	_check("none by day", Twilight.shadow(_state(2.0), 0.0).w == 0.0)
	_check("none at night", Twilight.shadow(_state(-8.0), 0.0).w == 0.0)


## Transmittances of the atmosphere model by height, sun elevation -> [3000 m, 6000 m, 9000 m], red and green.
const MODEL := {
	2.0: [Vector2(0.320, 0.166), Vector2(0.397, 0.263), Vector2(0.446, 0.354)],
	0.0: [Vector2(0.143, 0.042), Vector2(0.238, 0.100), Vector2(0.308, 0.177)],
	-1.0: [Vector2(0.051, 0.008), Vector2(0.128, 0.035), Vector2(0.215, 0.085)],
	-2.0: [Vector2(0.0, 0.0), Vector2(0.031, 0.004), Vector2(0.089, 0.019)],
}


func _height() -> void:
	for elevation: float in MODEL:
		var clouds := {sun = Vector2(elevation, 1.0), rest = Vector3.ZERO, whole = Vector3.ONE}
		for i in 3:
			var light := Twilight.cloud_gain(clouds, 3000.0 * (i + 1))
			var model: Vector2 = MODEL[elevation][i]
			_check("sunlight %d m up, sun at %s" % [3000 * (i + 1), elevation], absf(light.x - model.x) < 0.06 and absf(light.y - model.y) < 0.06, [light, model])
	var dusk := Twilight.clouds(_state(-1.0), 0.0)
	_check("the table's own height keeps its light", Twilight.cloud_gain(dusk, 1500.0).distance_to(Vector3.ONE) < 0.01)
	_check("a low cloud loses it first", Twilight.cloud_gain(dusk, 900.0).x < 1.0)
	_check("a high cloud keeps it", Twilight.cloud_gain(dusk, 9000.0).x > 2.0)
	_check("by day all heights are alike", Twilight.cloud_gain(Twilight.clouds(_state(30.0), 0.0), 9000.0) == Vector3.ONE)
	_check("under a closed deck too", Twilight.cloud_gain(Twilight.clouds(_state(-1.0), 1.0), 9000.0) == Vector3.ONE)
	var shade := _state(-4.0) # no direct sun at 1500 m
	_check("a cloud in the shade is blue, not yellow", (shade.cloud_lin as Vector3).z > (shade.cloud_lin as Vector3).x)


## What ridge_haze.gdshader makes of the four values.
static func _last_light(summits: Dictionary, height: float) -> Vector3:
	var low := Vector3(summits.low.x, summits.low.y, summits.low.z)
	var disc := smoothstep(-0.27, 0.27, float(summits.low.w) + Twilight.HORIZON_DIP * sqrt(height))
	return (low.lerp(summits.high, minf(height / 1500.0, 1.0)) * disc - (summits.main as Vector3)).max(Vector3.ZERO)


func _summits() -> void:
	var set_sun := Twilight.summits(_state(-0.7), 1.0)
	_check("the field is in the shade", (set_sun.main as Vector3).x < 0.001 and _last_light(set_sun, 5.0).x < 0.001)
	_check("a top is not, and its light is red", _last_light(set_sun, 1200.0).x > 0.02 and _red(_last_light(set_sun, 1200.0)) > 4.0)
	_check("it leaves the lower slope first", _last_light(set_sun, 300.0).x < _last_light(set_sun, 1200.0).x * 0.3)
	_check("gone when the sun is 1.6 degrees down", _last_light(Twilight.summits(_state(-1.6), 1.0), 1200.0) == Vector3.ZERO)
	_check("a card without sun has none", Twilight.summits(_state(-0.7), 0.0).high == Vector3.ZERO)
	_check("none by day", Twilight.summits(_state(20.0), 1.0).high == Vector3.ZERO)
	_check("at low sun a top gets a little more than the field", _last_light(Twilight.summits(_state(3.0), 1.0), 1200.0).x > 0.0)


func _off() -> void:
	SkyLight.enabled = false
	_check("the old light has none of it", Twilight.shadow(_state(-2.0), 0.0) == Vector4.ZERO
		and Twilight.clouds(_state(-2.0), 0.0).sun == Vector2.ZERO and Twilight.summits(_state(-0.5), 1.0).high == Vector3.ZERO)
	SkyLight.enabled = true
	_check("a fixed sky has none", Twilight.shadow({}, 0.0) == Vector4.ZERO and Twilight.clouds({}, 0.0).sun == Vector2.ZERO)
	var sky := Atmosphere.sky_material()
	_check("the fixed Day clears the sky material", sky.get_shader_parameter("dusk") == Vector4.ZERO
		and sky.get_shader_parameter("dusk_sun") == Vector2.ZERO)


## LGT-37: the light of a storm tower, shared out between sun, moon and sky.
func _tower() -> void:
	var noon := Twilight.tower(_state(45.0), 0.0, 1450.0, 6200.0)
	var whole: Vector3 = noon.sun_high + noon.fill_high + Vector3.ONE * noon.moon_share
	_check("by day the parts add up to the light of the clouds", whole.is_equal_approx(Vector3.ONE), str(whole))
	_check("by day most of it is sunlight", noon.sun_high.y > 0.6 and noon.moon_share < 0.01, str(noon))
	var dusk := Twilight.tower(_state(-1.0), 0.0, 1450.0, 6200.0)
	_check("after sunset the top has far more sun than the foot", dusk.sun_high.y > 2.0 * dusk.sun_low.y and dusk.sun_high.x > dusk.sun_high.z, str(dusk))
	var closed := Twilight.tower(_state(45.0), 1.0, 1450.0, 6200.0)
	_check("under a closed deck it has no lit side", closed.sun_high == Vector3.ZERO and closed.moon_share == 0.0)
	Conditions.session_preset = "night"
	var night := Twilight.tower(SkyState.state(Ephemeris.sky(Conditions.resolve(PackedStringArray()).when)), 0.0, 1450.0, 6200.0)
	Conditions.session_preset = ""
	_check("a full moon lights one side", night.moon_share > 0.3 and night.sun_high.length() < 0.01 and night.fill_high.y > 0.0, str(night))
	SkyLight.enabled = false
	_check("the old light leaves it flat", Twilight.tower(_state(45.0), 0.0, 1450.0, 6200.0).is_empty() and Twilight.tower({}, 0.0, 1450.0, 6200.0).is_empty())
	SkyLight.enabled = true


## The flowing choices, in the sky's own steps of 1.5 seconds, between which World draws a smooth change. No value may
## cross more than a seventh of its range in one, also when the main light passes from the sun to the moon. The view may
## get a third of an EV brighter or darker in one step, and the tone curve chosen at the start holds.
func _no_jump() -> void:
	for choice: String in Conditions.FLOWING:
		Conditions.session_preset = choice
		var when: Dictionary = Conditions.resolve(PackedStringArray()).when.duplicate()
		var passed := false
		var before := {}
		var source := ""
		for step in 260:
			when.hour += World.FLOW_STEP_SKY_S / 3600.0
			var state := SkyState.state(Ephemeris.sky(when))
			passed = passed or (source == "sun" and state.light_source == "moon")
			source = state.light_source
			var clouds := Twilight.clouds(state, 0.0)
			var cirrus := (state.cloud_lin as Vector3) * Twilight.cloud_gain(clouds, 9000.0)
			var now := {edge = Twilight.shadow(state, 0.0).z / 0.35, shown = Twilight.shadow(state, 0.0).w,
				top = _last_light(Twilight.summits(state, 1.0), 1200.0).x / 0.15, cirrus = log(maxf(cirrus.x, 1.0e-12)) / 20.0,
				view = log(state.exposure) / log(2.0) * 0.14 / 0.33, sky = log((state.zenith_lin as Vector3).y) / log(2.0) * 0.14 / 0.35}
			for key: String in now:
				if not before.is_empty() and absf(now[key] - before[key]) > 0.14:
					_check("%s: %s moves by %.3f in one step, sun at %.2f" % [choice, key, now[key] - before[key], state.sun_elevation_deg], false)
			before = now
		_check("%s passes from sun to moon" % choice, passed or choice != "moonrise")
	Conditions.session_preset = ""
