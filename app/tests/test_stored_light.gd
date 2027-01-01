## LGT-04: the factor that night light is stored with. The rule and the values sent to the renderer; the image itself
## is compared by tests/capture_lighting.gd with and without the factor.
extends SceneTree

const StoredLight := preload("res://render/world/stored_light.gd")
const World := preload("res://render/world/world.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool, detail := "") -> void:
	_checks += 1
	if not passed:
		_failures += 1
	print(("ok " if passed else "FAIL ") + label + ("" if detail.is_empty() else " (%s)" % detail))


func _run() -> void:
	_check("the fixed Day is stored as it is", StoredLight.gain_for(0.6, 1.0) == 1.0 and StoredLight.gain_for(0.2, 1.0) == 1.0)
	for exposure: float in [6.0, 37.2, 6272.0, 10000.0]:
		var gain := StoredLight.gain_for(exposure, 1.0)
		var left := exposure / gain / 0.6
		_check("exposure %.0f leaves a daylight-sized exposure" % exposure, left > 0.7 and left < 1.42 and fposmod(log(gain) / log(2.0), 1.0) < 1e-6, "gain %.0f" % gain)
		_check("exposure %.0f settles in one step" % exposure, StoredLight.gain_for(exposure, gain) == gain)
	for most: float in [StoredLight.MAX_GAIN, StoredLight.MAX_GAIN_MOBILE]:
		_check("the factor stops at %.0f" % most, StoredLight.gain_for(900000.0, 1.0, most) == most
			and StoredLight.gain_for(900000.0, most, most) == most)
	# The largest 16-bit float, and the smallest that every GPU keeps.
	_check("twice the factor and its inverse fit Mobile's 16-bit floats", StoredLight.MAX_GAIN_MOBILE * 2.0 < 65504.0
		and 0.5 / StoredLight.MAX_GAIN_MOBILE > pow(2.0, -14.0))
	_check("only Mobile's 16-bit image needs the second half taken out of sky light",
		StoredLight.sky_reads_twice("mobile", true, 8.0) == 2.0 and StoredLight.sky_reads_twice("mobile", true, 1.0) == 1.0
		and StoredLight.sky_reads_twice("mobile", false, 8.0) == 1.0 and StoredLight.sky_reads_twice("forward_plus", true, 8.0) == 1.0)
	_check("Mobile reads the fill's direction by day and at golden hour", StoredLight.map_share("mobile", 0.086, 1.0) == 1.0
		and StoredLight.map_share("mobile", 0.039, 2.0) == 1.0)
	_check("and takes it from the flat colour at night", StoredLight.map_share("mobile", 1.0e-7, 4096.0) == 0.0)
	_check("High always reads the map", StoredLight.map_share("forward_plus", 1.0e-7, 16384.0) == 1.0)
	# Adaptation wanders by a few percent around a threshold: the factor must not follow it back and forth.
	var current := 1.0
	var changes := 0
	for step in 400:
		var next := StoredLight.gain_for(1000.0 * (1.0 + 0.1 * sin(step * 0.7)), current)
		if next != current:
			changes += 1
		current = next
	_check("a wandering exposure changes the factor once", changes == 1, str(changes))
	current = 1.0
	changes = 0
	for step in 1200:
		var next := StoredLight.gain_for(0.6 * exp(step * 0.01), current)
		_check_step(next, current)
		changes += int(next != current)
		current = next
	_check("dusk moves through single powers of two", changes >= 10 and changes <= 18 and current == StoredLight.MAX_GAIN, "%d changes, %.0f" % [changes, current])
	for bad: float in [NAN, INF, 0.0, -1.0]:
		_check("an invalid exposure keeps the factor (%s)" % bad, StoredLight.gain_for(bad, 64.0) == 64.0)
	var owner := World.OwnedWorldEnvironment.new()
	owner.environment = Environment.new()
	owner.environment.tonemap_exposure = 6272.0
	root.add_child(owner)
	if not StoredLight.supported():
		_check("a renderer without a device never uses it", not RenderingServer.frame_pre_draw.is_connected(owner.stored_light._before_draw))
	owner.stored_light._owner = weakref(owner)
	owner.stored_light._before_draw()
	_check("the environment keeps its true values", owner.environment.tonemap_exposure == 6272.0
		and owner.environment.fog_light_energy == 1.0 and owner.environment.background_energy_multiplier == 1.0)
	var most := StoredLight.MAX_GAIN_MOBILE if RenderingServer.get_current_rendering_method() == "mobile" else 8192.0
	_check("lamps and emission get the factor from the camera attributes", owner.camera_attributes != null
		and owner.camera_attributes.exposure_multiplier == owner.stored_light.gain and owner.stored_light.gain == most
		and StoredLight.Exposure.stored == most, str(owner.stored_light.gain))
	owner.environment.tonemap_exposure = 0.6
	owner.stored_light._before_draw()
	_check("by day the attributes are removed", owner.camera_attributes == null and StoredLight.Exposure.stored == 1.0)
	# Exercise the same release path as a controller retiring while Home stays visible.
	owner.stored_light.detach()
	owner.environment.tonemap_exposure = 823803.0
	owner.stored_light._watch(owner, true)
	_check("moonless Home primes emission before the first draw", owner.stored_light.gain > 1.0
		and owner.camera_attributes != null and owner.camera_attributes.exposure_multiplier == StoredLight.Exposure.stored
		and StoredLight.Exposure.stored == owner.stored_light.gain)
	owner.stored_light.detach()
	_check("retiring Full restores the same night environment", owner.camera_attributes == null
		and owner.environment.tonemap_exposure == 823803.0 and owner.stored_light.gain == 1.0
		and StoredLight.Exposure.stored == 1.0 and not RenderingServer.frame_pre_draw.is_connected(owner.stored_light._before_draw))
	owner.free()
	print("%d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check_step(next: float, current: float) -> void:
	if next != current and next != current * 2.0:
		_check("one octave at a time", false, "%.0f to %.0f" % [current, next])
