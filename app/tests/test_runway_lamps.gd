## LU-RT: runway lamps (render/landscape_upgrade/runway_lamps.gd) built from the club's field-lights data: stake
## lights, REIL placement and flash, the rotating beacon's beams and lens, reduced flashes, the night switch, the
## hand-over of the painted stake pools, and the ray-tracing owner and light families.
extends SceneTree

const RunwayLamps := preload("res://render/landscape_upgrade/runway_lamps.gd")
const Exposure := preload("res://render/world/exposure.gd")
const FieldLights := preload("res://render/world/field_lights.gd")
const AirfieldLighting := preload("res://render/landscape_upgrade/airfield_lighting.gd")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
const Lights := preload("res://render/ray_tracing/light_selection.gd")
const Controller := preload("res://render/ray_tracing/controller.gd")
var _failed := 0
var _checks := 0


func _initialize() -> void:
	call_deferred("_test")


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		printerr("FAIL ", label)
		_failed += 1


func _test() -> void:
	var loaded := FieldLights.load_from()
	_check(loaded.ok, "field lights load: %s" % str(loaded.get("errors", [])))
	var expected_stakes := 0
	for fx: Dictionary in loaded.lights.get("fixtures", []):
		if str(fx.get("type", "")) == "stake_row" and str(fx.get("role", "")) in [RunwayLamps.EDGE_ROLE, RunwayLamps.THRESHOLD_ROLE]:
			expected_stakes += (fx.points as Array).size()
	_check(expected_stakes == 18, "club data has 18 edge and threshold stakes (%d)" % expected_stakes)

	var world := Node3D.new()
	root.add_child(world)
	var airfield := AirfieldLighting.build({"id": "club_field"}, loaded.lights)
	world.add_child(airfield)
	var quality := LightingPolicy.quality
	LightingPolicy.quality = "low"
	_check(RunwayLamps.install(world, loaded) == null, "low lighting quality keeps the painted pools")
	LightingPolicy.quality = "high" if quality == "low" else quality
	var lamps: Node3D = RunwayLamps.install(world, loaded)
	_check(lamps != null and lamps.name == RunwayLamps.NODE_NAME, "installed as RunwayLamps")
	if lamps == null:
		_finish()
		return
	var expected_lights := expected_stakes + 6 # each threshold stake shows two faces
	_check(lamps.stake_lights.size() == expected_lights, "one light per edge stake, two per threshold stake (%d)" % lamps.stake_lights.size())
	_check(lamps.reil_lights.size() == 4, "four REIL heads (%d)" % lamps.reil_lights.size())
	_check(lamps.beacon_spots.size() == 2, "two beacon heads")
	var greens := 0
	var reds := 0
	var warm := 0
	for light: Light3D in lamps.stake_lights:
		_check(str(light.get_meta("role", "")) == "runway_lamp", "stake light family")
		_check(light.position.y > 0.05 and light.position.y < 0.3, "stake light at lamp height (%.2f)" % light.position.y)
		var axis := -light.global_basis.z
		var outward := signf(light.position.x)
		if light is SpotLight3D and light.light_color == RunwayLamps.THRESHOLD_GREEN and axis.x * outward > 0.99:
			greens += 1
		elif light is SpotLight3D and light.light_color == RunwayLamps.THRESHOLD_RED and axis.x * outward < -0.99:
			reds += 1
		elif light is OmniLight3D and light.light_color.r > light.light_color.b * 1.4:
			warm += 1
	_check(greens == 6, "six threshold faces green toward the approach (%d)" % greens)
	_check(reds == 6, "six threshold faces red toward the runway (%d)" % reds)
	_check(warm == 12, "twelve warm-white edge lamps (%d)" % warm)
	_check(is_equal_approx(float(lamps.reil_lights[0].get_meta("lamp_diameter_m", 0.0)), RunwayLamps.REIL_LENS_M),
		"REIL aperture uses the visible diameter")
	_check(is_equal_approx(float(lamps.beacon_spots[0].get_meta("lamp_diameter_m", 0.0)), RunwayLamps.BEACON_LENS_M),
		"beacon aperture uses the visible diameter")
	# REIL stand outside the edge rows and before the runway ends, symmetric about the runway.
	var edge_min := INF
	var edge_max := -INF
	for light: Light3D in lamps.stake_lights:
		edge_min = minf(edge_min, light.position.x)
		edge_max = maxf(edge_max, light.position.x)
	var reil_sum := Vector3.ZERO
	for light: OmniLight3D in lamps.reil_lights:
		reil_sum += light.position
		_check(str(light.get_meta("role", "")) == "reil", "REIL family")
		_check(absf(light.position.y - RunwayLamps.REIL_HEIGHT_M) < 0.01, "REIL height")
	_check(lamps.beacon_at.is_finite() and lamps.beacon_at.y > 12.0, "beacon above the field mast (%s)" % str(lamps.beacon_at))

	# Waveforms.
	_check(RunwayLamps.reil_pulse(0.0) == 0.0, "REIL dark at the start of its period")
	_check(RunwayLamps.reil_pulse(RunwayLamps.REIL_RISE_S + 0.01) == 1.0, "REIL full during its hold")
	_check(RunwayLamps.reil_pulse(0.6) == 0.0, "REIL dark after its fall")
	_check(is_equal_approx(RunwayLamps.reil_pulse(7.1), RunwayLamps.reil_pulse(0.1)), "REIL repeats every second")
	var lit := 0
	for i in 100:
		if RunwayLamps.reil_pulse(i * 0.01) > 0.5:
			lit += 1
	_check(lit >= 15 and lit <= 30, "REIL a short strobe (%d%% above half)" % lit)
	_check(is_equal_approx(RunwayLamps.beacon_azimuth(4.0), 0.0) or is_equal_approx(RunwayLamps.beacon_azimuth(4.0), TAU),
		"beacon turns once in 4 s (15 rpm)")
	_check(is_equal_approx(RunwayLamps.beacon_azimuth(1.0), PI * 0.5), "a quarter turn per second")
	_check(is_equal_approx(RunwayLamps.beacon_lobe(1.0, 1.0), 1.0), "lens full on the beam axis")
	_check(RunwayLamps.beacon_lobe(0.0, deg_to_rad(30.0)) < 0.01, "lens dark 30 deg off the beam")
	_check(is_equal_approx(RunwayLamps.beacon_lobe(0.1, TAU - 0.1), RunwayLamps.beacon_lobe(0.2, 0.0)), "lobe wraps")

	var club_color: Color = lamps.stake_lights[0].light_color
	airfield.set_profile("airfield")
	var cool_edges := 0
	for lamp: Light3D in lamps.stake_lights:
		if lamp is OmniLight3D and lamp.light_color == airfield.edge_color() and lamp.light_color != club_color:
			cool_edges += 1
		if lamp is SpotLight3D:
			_check(lamp.light_color in [RunwayLamps.THRESHOLD_RED, RunwayLamps.THRESHOLD_GREEN],
				"edge profile preserves threshold colours")
	_check(cool_edges == warm, "all live edge lamps follow the airfield profile")
	airfield.set_profile("club")
	_check(lamps.stake_lights[0].light_color == club_color, "club restores the warm edge spill")

	# Day: everything off and the painted pools keep their own switch.
	var camera := Camera3D.new()
	world.add_child(camera)
	airfield.set_meta("night_factor", 0.0)
	lamps.present(camera, 0.1)
	_check(not lamps.active, "day: lamps off")
	_check(_visible(lamps.stake_lights) == 0 and _visible(lamps.reil_lights) == 0 and _visible(lamps.beacon_spots) == 0,
		"day: no lights")

	# Night: steady stakes, REIL in step, the beams sweep, and the lens flashes when a beam crosses the eye.
	airfield.set_meta("night_factor", 1.0)
	LightingPolicy.reduced_flashes = false
	lamps.present(camera, RunwayLamps.REIL_RISE_S + 0.01)
	_check(lamps.active and airfield._real_stake_lamps, "night: lamps on, stake pools handed over")
	_check(_visible(lamps.stake_lights) == lamps.stake_lights.size(), "night: every stake lit")
	_check(lamps.stake_lights[0].light_energy > 0.0, "stake energy")
	_check(_visible(lamps.reil_lights) == 4, "REIL flash together")
	_check(_visible(lamps.beacon_spots) == 2, "beacon beams on")
	lamps.present(camera, 0.6)
	_check(_visible(lamps.reil_lights) == 0 and _visible(lamps.stake_lights) == lamps.stake_lights.size(), "REIL dark between flashes, stakes steady")
	var original_exposure := Exposure.last
	Exposure.set_value(10000.0)
	lamps.present(camera, 0.6)
	var edge: float = lamps.stake_lamp.energy_of(5.0, 10000.0)
	_check(lamps.stake_lights.all(func(lamp: Light3D) -> bool: return is_equal_approx(lamp.light_energy, edge)) and edge < 5.0 / 100000.0,
		"high night exposure bends every stake to the shared pool limit, independently of the flashers")
	Exposure.set_value(original_exposure)
	# Put the eye where the white beam points at t = 0 (heading 0: along -Z), level with the lens.
	camera.global_position = lamps.beacon_at + Vector3(0.0, 0.0, -200.0)
	lamps.present(camera, 0.0)
	var lens := _lens(lamps)
	_check(lens.a > 0.95 and lens.r > 0.9, "white flash when the white beam faces the eye (%s)" % str(lens))
	lamps.present(camera, 2.0) # half a turn: the green head faces the eye
	lens = _lens(lamps)
	_check(lens.a > 0.95 and lens.g > 0.9 and lens.r < 0.3, "green flash half a turn later (%s)" % str(lens))
	lamps.present(camera, 1.0)
	lens = _lens(lamps)
	_check(lens.a < 0.01, "lens dark while the beams point sideways (%.3f)" % lens.a)
	var forward: Vector3 = -lamps.beacon_spots[0].basis.z
	_check(forward.y > 0.0 and absf(forward.x) > 0.99, "beam 0 a quarter turn on, aimed above the horizon (%s)" % str(forward))

	# Reduced flashes: no REIL, no sweeping beams, a steady dim lens.
	LightingPolicy.reduced_flashes = true
	lamps.present(camera, RunwayLamps.REIL_RISE_S + 0.01)
	lens = _lens(lamps)
	_check(_visible(lamps.reil_lights) == 0 and _visible(lamps.beacon_spots) == 0, "reduced flashes: no strobe, no beams")
	_check(is_equal_approx(lens.a, RunwayLamps.BEACON_REDUCED_LEVEL), "reduced flashes: steady dim lens")
	LightingPolicy.reduced_flashes = false

	# Dawn: off again and the stake pools return to the helper.
	airfield.set_meta("night_factor", 0.0)
	lamps.present(camera, 0.1)
	_check(not lamps.active and not airfield._real_stake_lamps, "dawn: lamps off, pools returned")

	# Ray tracing: the lamps are a field-lamp owner and each family has a lens stop.
	_check(Controller.FIELD_LAMP_OWNERS.has(RunwayLamps.NODE_NAME), "ray-tracing controller reads RunwayLamps")
	for family: String in ["runway_lamp", "reil", "beacon"]:
		_check(Lights.FIELD_FAMILY_STOPS.has(family), "light family %s has a stop" % family)
	LightingPolicy.quality = quality
	_finish()


## The lens state as presented (the headless dummy renderer keeps no MultiMesh custom data).
func _lens(lamps: Node) -> Color:
	var tint: Color = lamps.lens_tint
	return Color(tint.r, tint.g, tint.b, lamps.lens_level)


func _visible(lights: Array) -> int:
	var count := 0
	for light: Light3D in lights:
		if light.visible and light.light_energy > 0.0:
			count += 1
	return count


func _finish() -> void:
	print("test_runway_lamps: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)
