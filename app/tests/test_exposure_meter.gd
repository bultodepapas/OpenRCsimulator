## LGT-13: exposure from the light where the pilot looks. Checks the grey-card targets, a smooth day-to-night curve, the
## sky card, that flashes and carried lamps never move it, and that flights past the sun and the floods do not pump.
## Run: godot --headless --path . --script res://tests/test_exposure_meter.gd
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const Conditions := preload("res://render/world/conditions.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const SkyState := preload("res://render/world/sky_state.gd")
const World := preload("res://render/world/world.gd")

## [sun, moon elevation, lowest and highest grey card on the display before the tone curve].
const TARGETS: Array[Array] = [[60.0, -30.0, 0.12, 0.145], [45.0, -30.0, 0.12, 0.14], [5.0, -30.0, 0.055, 0.09],
	[0.0, -30.0, 0.035, 0.06], [-4.0, -30.0, 0.03, 0.045], [-8.0, -30.0, 0.012, 0.022], [-30.0, 45.0, 0.015, 0.025], [-30.0, -30.0, 0.0025, 0.005]]
const FRAME_S := 1.0 / 60.0

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# LGT-22: natural light puts 23% more light under a high sun and less under a low one, where the bright horizon
	# keeps the eye from opening further. Golden hour is darker on purpose (METER_TABLE_NATURAL).
	var natural: bool = SkyState.SkyLight.enabled
	for row: Array in TARGETS:
		var state := _sky(row[0], row[1])
		var grey := _grey(state, float(state.exposure))
		_check("grey card with the sun at %s°, moon at %s°" % [row[0], row[1]], 
			grey >= row[2] * ((0.6 if row[0] == 5.0 else 0.9) if natural else 1.0) and grey <= row[3] * (1.1 if natural else 1.0), "%.4f" % grey)
	_curve()
	_card()
	_every_hour_every_sky()
	_views()
	print("Exposure meter: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _curve() -> void:
	var last := 0.0
	var steepest := 0.0
	var falls := 0
	var brightest := 0.0
	for i in 900:
		var state := _sky(60.0 - i * 0.1, -30.0)
		var now := log(float(state.exposure))
		if i > 0:
			steepest = maxf(steepest, now - last)
			falls += int(now < last - 1e-9)
		last = now
		brightest = maxf(brightest, float(state.exposure) * float(state.meter_sky))
	_check("exposure only rises as the sun goes down", falls == 0, str(falls))
	_check("no jump between tenths of a degree (24 s of dusk)", steepest < 0.25, "%.3f" % steepest)
	_check("the brightest sky stays under its limit", brightest <= SkyState.METER_SKY_MAX * 1.0001, "%.3f" % brightest)


func _card() -> void:
	var night := _sky(-30.0, 45.0)
	_check("no card: the hour's own exposure", is_equal_approx(SkyState.adapted_gain(night, Atmosphere.card_light(), 0.0), float(night.gain)))
	Atmosphere.commit_appearance(Atmosphere.prepare_appearance(SkyConfig.for_preset("electrical_storm")))
	var storm := Atmosphere.card_light()
	var gain := SkyState.adapted_gain(night, storm, 0.0)
	var light := float(night.meter_direct) * float(storm.sun) + float(night.meter_fill) * float(storm.fill)
	var share := light / (float(night.meter_direct) + float(night.meter_fill))
	_check("a storm dims the ground", share < 0.3, "%.3f" % share)
	_check("the eye opens under it", gain > float(night.gain) * 1.5, "%.2f" % (gain / float(night.gain)))
	_check("the storm still looks darker", gain * share < float(night.gain) * 0.9, "%.2f" % (gain * share / float(night.gain)))
	if SkyState.SkyLight.enabled: # a closed deck has no bright band to protect, so its field stays readable
		for id: String in ["overcast", "electrical_storm"]:
			Atmosphere.commit_appearance(Atmosphere.prepare_appearance(SkyConfig.for_preset(id)))
			for sun: float in [45.0, 6.0]:
				var now := _under_sky(_sky(sun, -30.0))
				_check("%s, sun at %.0f°: not as dark as under a low sun" % [id, sun], float(now.grey) >= 0.044, "%.4f" % now.grey)
		Atmosphere.state = {}
	Atmosphere.commit_appearance(Atmosphere.prepare_appearance(SkyConfig.for_preset("classic")))


## LGT-07: every sky card from high sun to deep night, with and without a moon, through the functions that draw the sky.
func _every_hour_every_sky() -> void:
	for id: String in SkyConfig.EXPECTED_PRESET_IDS:
		Atmosphere.configure_appearance(SkyConfig.for_preset(id))
		for moon: float in [-30.0, 45.0]:
			var where := "%s, moon at %.0f°: " % [id, moon]
			var floor_grey := _under_sky(_sky(-30.0, -30.0)).grey as float
			var worst := {agree = 0.0, sky = 0.0, grey = INF, red = 0.0, rise = 0.0}
			var at := {agree = 0.0, sky = 0.0, grey = 0.0, red = 0.0, rise = 0.0}
			var last := INF
			for i in 157:
				var sun := 60.0 - i * 0.5
				var now := _under_sky(_sky(sun, moon))
				# LGT-26: between 24° and 2° the scattered sky draws the glow around the sun itself, and this band gets
				# darker. The meter keeps the full band, so there it may only see too much.
				var differs := float(now.drawn) / float(now.metered) - 1.0
				_keep(worst, at, "agree", maxf(differs, 0.0) if Atmosphere._daylight_weight({}) > 0.0 else absf(differs), sun)
				_keep(worst, at, "sky", float(now.drawn) * float(now.exposure), sun)
				if float(now.grey) < float(worst.grey):
					worst.grey = now.grey
					at.grey = sun
				if sun <= -4.0:
					_keep(worst, at, "red", (now.fill as Vector3).x / (now.fill as Vector3).z, sun)
				_keep(worst, at, "rise", float(now.grey) / last - 1.0, sun)
				last = now.grey
			_check(where + "the meter sees the sky that is drawn", worst.agree < 0.05, "%.3f at %.1f°" % [worst.agree, at.agree])
			_check(where + "the horizon keeps its colour", worst.sky <= SkyState.METER_SKY_MAX * 1.01, "%.2f at %.1f°" % [worst.sky, at.sky])
			_check(where + "never darker than a moonless night", worst.grey >= floor_grey * 0.99, "%.4f of %.4f at %.1f°" % [worst.grey, floor_grey, at.grey])
			_check(where + "no red fill in twilight", worst.red <= (1.05 if SkyState.SkyLight.enabled else 1.0), "%.2f at %.1f°" % [worst.red, at.red])
			_check(where + "the field does not brighten as the sun sinks", worst.rise < 0.01, "%.3f at %.1f°" % [worst.rise, at.rise])
	Atmosphere.state = {}
	Atmosphere.configure_appearance(SkyConfig.for_preset("classic"))


static func _keep(worst: Dictionary, at: Dictionary, key: String, value: float, sun: float) -> void:
	if value > float(worst[key]):
		worst[key] = value
		at[key] = sun


static func _under_sky(state: Dictionary) -> Dictionary:
	Atmosphere.state = state
	var card := Atmosphere.card_light(state)
	var exposure := float(Atmosphere.Spec.ATMOSPHERE.exposure) * SkyState.adapted_gain(state, card, 0.0)
	var env := Environment.new()
	Atmosphere.apply_state_to_environment(env)
	var fill := env.ambient_light_color.srgb_to_linear()
	return {exposure = exposure, fill = Vector3(fill.r, fill.g, fill.b),
		grey = (float(state.meter_direct) * float(card.sun) + float(state.meter_fill) * float(card.fill)) * exposure * SkyState.METER_GREY,
		metered = float(state.meter_sky) * float(card.sky),
		drawn = (Atmosphere.visual_haze_linear() + Atmosphere._visual_lobe_linear()).dot(Vector3(0.2126, 0.7152, 0.0722))}


func _views() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var field: Dictionary = FieldLoader.load_from().field
	var built := World.build(holder, field, Callable(), Conditions.resolve(PackedStringArray(["--time_of_day=night_dark"])))
	var env: Environment = built.environment
	var camera := Camera3D.new()
	camera.fov = 60.0
	holder.add_child(camera)
	var target := Vector3(0.0, 15.0, -30.0)
	camera.look_at_from_position(Vector3(0.0, 1.7, 8.0), target, Vector3.UP)
	var before := World.view_exposure(target, camera)
	var flash := OmniLight3D.new()
	flash.light_energy = 1000.0
	holder.add_child(flash)
	flash.global_position = target + Vector3.UP
	var bolt := DirectionalLight3D.new()
	bolt.light_energy = 10.0
	holder.add_child(bolt)
	_check("a strobe and a lightning flash leave the exposure alone", World.view_exposure(target, camera) == before)
	var lit := World._flood_light(Vector3(20.0, 0.0, -10.0))
	_check("the floods light the runway", lit > 0.0, str(lit))

	# A pass from the dark over the floodlit runway and away again, with a chase view.
	var first := _pass(env, camera)
	var again := _pass(env, camera)
	_check("two replays give the same exposure", first == again)
	var steepest := 0.0
	var turns := 0
	for i in range(1, first.size()):
		steepest = maxf(steepest, absf(log(first[i] / first[i - 1])))
		if i > 1 and signf(first[i] - first[i - 1]) * signf(first[i - 1] - first[i - 2]) < 0.0:
			turns += 1
	_check("the pass moves the exposure", _smallest(first) < first[0] * 0.8, "%s from %s" % [_smallest(first), first[0]])
	_check("in steps too small to see", steepest < 0.08, "%.3f" % steepest)
	_check("down once and up once, without pumping", turns <= 2, str(turns))
	holder.free()

	# By day the exposure belongs to the hour, so a loop past the sun cannot move it.
	holder = Node3D.new()
	root.add_child(holder)
	built = World.build(holder, field, Callable(), Conditions.resolve(PackedStringArray(["--time_of_day=golden_hour"])))
	camera = Camera3D.new()
	holder.add_child(camera)
	var goals := {}
	for i in 72:
		var angle := TAU * i / 72.0
		var at := Vector3(0.0, 40.0 + 20.0 * sin(angle), -60.0 + 20.0 * cos(angle))
		camera.look_at_from_position(Vector3(0.0, 1.7, 8.0), at, Vector3.UP)
		goals[World.view_exposure(at, camera)] = true
	_check("a loop past the sun holds the exposure", goals.size() == 1, str(goals.size()))
	holder.free()


## Exposure at every frame of a 30 m/s pass along the runway.
func _pass(env: Environment, camera: Camera3D) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	World._adapt_clock = -1.0
	for i in 600:
		var at := Vector3(-150.0 + 30.0 * FRAME_S * i, 4.0, -8.0)
		camera.look_at_from_position(at + Vector3(-6.0, 2.5, 0.0), at, Vector3.UP)
		out.append(World.adapt(env, at, i * FRAME_S, camera))
	return out


static func _smallest(values: PackedFloat64Array) -> float:
	var least := INF
	for value: float in values:
		least = minf(least, value)
	return least


static func _sky(sun_deg: float, moon_deg: float) -> Dictionary:
	return SkyState.state({sun = {azimuth_deg = 225.0, elevation_deg = sun_deg}, moon = {azimuth_deg = 0.0, elevation_deg = moon_deg,
		illuminated = 1.0 if moon_deg > 0.0 else 0.0, phase_angle_deg = 0.0 if moon_deg > 0.0 else 180.0}, lst_deg = 0.0})


static func _grey(state: Dictionary, exposure: float) -> float:
	return (float(state.meter_direct) + float(state.meter_fill)) * exposure * SkyState.METER_GREY


func _check(what: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: %s %s" % [what, detail])
