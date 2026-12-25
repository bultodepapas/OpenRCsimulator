## LGT-35: colours fade under the moon and stars, and what a lamp lights keeps its colour (render/world/night_eyes.gd).
## Headless: the numbers. With a renderer that has the lookup (High, Mobile) also the picture.
extends SceneTree

const NightEyes := preload("res://render/world/night_eyes.gd")
const SkyLight := preload("res://render/world/sky_light.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const SkyState := preload("res://render/world/sky_state.gd")
const Ephemeris := preload("res://render/world/ephemeris.gd")
const Conditions := preload("res://render/world/conditions.gd")
const Preferences := preload("res://render/field_detail_preferences.gd")
const FULL_MOON := 40000.0 # exposures of the game, 26 September and 11 September 2026 at 23:00
const STARS := 800000.0

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_go.call_deferred()


func _check(name: String, passed: bool, detail := "") -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL: %s %s" % [name, detail])


func _go() -> void:
	SkyLight.enabled = true
	var before := Time.get_ticks_usec()
	NightEyes._make(STARS, 1.0)
	print("one table: %.1f ms on a worker thread" % ((Time.get_ticks_usec() - before) / 1000.0))
	_numbers()
	_setting()
	_when()
	await _dusk()
	if DisplayServer.get_name() != "headless" and NightEyes.supported():
		await _picture()
	print("night eyes: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _colourful(colour: Color) -> float:
	return maxf(colour.r, maxf(colour.g, colour.b)) - minf(colour.r, minf(colour.g, colour.b))


func _numbers() -> void:
	_check("rods do nothing in daylight", NightEyes.rods(1000.0) < 0.0001)
	_check("rods and cones share twilight", NightEyes.rods(NightEyes.ROD_HALF) == 0.5)
	_check("only rods see by starlight", NightEyes.rods(0.0005) > 0.98)
	var grass := Color(0.10, 0.17, 0.10)
	var by_moon := NightEyes.seen(grass, FULL_MOON)
	var by_stars := NightEyes.seen(grass, STARS)
	_check("moonlit grass loses most of its green", _colourful(by_moon) < _colourful(grass) and by_moon.g - maxf(by_moon.r, by_moon.b) < 0.02, str(by_moon))
	_check("it turns bluish, not violet", by_moon.b > by_moon.r and by_moon.g > by_moon.r, str(by_moon))
	_check("less light, less colour", by_stars.g - by_stars.b < by_moon.g - by_moon.b + 0.001, "%s %s" % [by_moon, by_stars])
	for level: float in [0.02, 0.08, 0.2]:
		var grey := Color(level, level, level)
		_check("grey %.2f stays as bright" % level, absf(NightEyes.seen(grey, STARS).srgb_to_linear().get_luminance() / grey.srgb_to_linear().get_luminance() - 1.0) < 0.05, str(NightEyes.seen(grey, STARS)))
	_check("black stays black", NightEyes.seen(Color.BLACK, STARS) == Color.BLACK)
	_check("white stays white", NightEyes.seen(Color.WHITE, STARS).is_equal_approx(Color.WHITE))
	for lit: Color in [Color(0.9, 0.55, 0.2), Color(0.3, 0.2, 0.08), Color(0.85, 0.9, 0.8), Color(0.5, 0.03, 0.03), Color(0.05, 0.75, 0.2)]:
		var seen := NightEyes.seen(lit, STARS)
		_check("fire, floodlight and signal lights keep their colour", Vector3(seen.r - lit.r, seen.g - lit.g, seen.b - lit.b).length() < 0.02, "%s %s" % [lit, seen])
	_check("off changes nothing", NightEyes.seen(grass, STARS, 0.0).is_equal_approx(grass))
	var faint := NightEyes.seen(grass, STARS, 0.5)
	_check("Faint lies between", _colourful(faint) < _colourful(grass) and faint.g - faint.b > by_stars.g - by_stars.b)
	_check("the change starts unseen", _far(NightEyes.ON_EXPOSURE) < 0.02, str(_far(NightEyes.ON_EXPOSURE)))


## Largest change over all colours of the table that have some light.
func _far(exposure: float) -> float:
	var most := 0.0
	for r in 9:
		for g in 9:
			for b in 9:
				var colour := Color(r, g, b) / 8.0
				if colour.srgb_to_linear().get_luminance() > 0.02:
					var seen := NightEyes.seen(colour, exposure)
					most = maxf(most, maxf(absf(seen.r - colour.r), maxf(absf(seen.g - colour.g), absf(seen.b - colour.b))))
	return most


func _setting() -> void:
	_check("Settings offers every strength", DisplayPreferences.NIGHT_VISION_LEVELS == Array(NightEyes.CHOICES.keys(), TYPE_STRING, "", null))
	var config := DisplayPreferences.DEFAULTS.duplicate()
	config.night_vision = "off"
	Preferences.apply(self, config)
	_check("the choice reaches the picture", NightEyes.strength == 0.0)
	Preferences.apply(self, DisplayPreferences.DEFAULTS)
	_check("it is on by default", NightEyes.strength == 1.0)


func _when() -> void:
	var fixed_day := Environment.new()
	fixed_day.tonemap_exposure = STARS
	NightEyes.follow(fixed_day)
	_check("a Day without a clock has none", not fixed_day.adjustment_enabled)
	Atmosphere.state = SkyState.state(Ephemeris.sky(Conditions.resolve(PackedStringArray(["--date=2026-09-11", "--time=23:00"])).when))
	var environment := Environment.new()
	environment.tonemap_exposure = STARS
	NightEyes.follow(environment)
	_check("by night it is on where the renderer has it", environment.adjustment_enabled == NightEyes.supported())
	if environment.adjustment_enabled:
		_check("black and white meet the first and last entry", is_equal_approx(environment.adjustment_contrast, (NightEyes.SIZE - 1.0) / NightEyes.SIZE))
	SkyLight.enabled = false
	NightEyes.follow(environment)
	_check("the old light has none", not environment.adjustment_enabled)
	SkyLight.enabled = true
	NightEyes.strength = 0.0
	NightEyes.follow(environment)
	_check("Off has none", not environment.adjustment_enabled)
	NightEyes.strength = 1.0
	environment.tonemap_exposure = 1.0
	NightEyes.follow(environment)
	_check("day has none", not environment.adjustment_enabled)


## An evening in one session: the first table comes from a worker thread, a new world and a jump have theirs at once.
func _dusk() -> void:
	if not NightEyes.supported():
		return
	var evening := Environment.new()
	NightEyes._made = {}
	NightEyes.follow(evening)
	evening.tonemap_exposure = NightEyes.ON_EXPOSURE * 1.1
	NightEyes.follow(evening)
	_check("nightfall does not wait for its first table", not evening.adjustment_enabled and NightEyes._task >= 0)
	for frame in 60:
		if evening.adjustment_enabled:
			break
		await process_frame
		OS.delay_msec(5)
	_check("the table comes by itself, without another call", evening.adjustment_enabled and NightEyes._task < 0)
	evening.tonemap_exposure *= 1.2
	NightEyes.follow(evening)
	_check("a small step keeps the old table for a moment", evening.adjustment_enabled and NightEyes._task >= 0)
	evening.tonemap_exposure = STARS
	NightEyes.follow(evening)
	_check("a jump is right at once", evening.adjustment_enabled and NightEyes._task < 0 and NightEyes._fits({step = _step(STARS), strength = 1.0}))
	NightEyes.choose(0.5)
	_check("a new choice too", NightEyes._made.strength == 0.5)
	NightEyes.choose(0.0)
	_check("Off shows without another call, as Home needs", not evening.adjustment_enabled)
	NightEyes.choose(1.0)
	for frame in 60:
		if evening.adjustment_enabled:
			break
		await process_frame
		OS.delay_msec(5)
	_check("and so does on", evening.adjustment_enabled and NightEyes._made.strength == 1.0)
	NightEyes._made = {}
	var other := Environment.new()
	other.tonemap_exposure = STARS
	NightEyes.follow(other)
	_check("a new world by night is right from its first frame", other.adjustment_enabled)


static func _step(exposure: float) -> int:
	return roundi(log(exposure) / log(2.0) * NightEyes.STEPS_PER_STOP)


## The same colours through the engine's own lookup.
func _picture() -> void:
	var paints: Array[Color] = [Color.BLACK, Color(0.03, 0.03, 0.03), Color(0.10, 0.17, 0.10), Color(0.2, 0.2, 0.25), Color(0.9, 0.55, 0.2), Color(0.5, 0.03, 0.03), Color.WHITE]
	var view := SubViewport.new()
	view.size = Vector2i(16 * paints.size(), 16)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.0
	view.add_child(camera)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	camera.environment = environment
	for index in paints.size():
		var card := MeshInstance3D.new()
		card.mesh = QuadMesh.new()
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = paints[index]
		card.material_override = material
		card.position = Vector3(index - 0.5 * (paints.size() - 1), 0.0, -1.0)
		view.add_child(card)
	# The lookup of one exposure on cards drawn at exposure 1, so that their colours are known.
	environment.tonemap_exposure = STARS
	NightEyes.follow(environment)
	environment.tonemap_exposure = 1.0
	for frame in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var picture := view.get_texture().get_image()
	for index in paints.size():
		var got := picture.get_pixel(16 * index + 8, 8)
		var law := NightEyes.seen(paints[index], pow(2.0, _step(STARS) / NightEyes.STEPS_PER_STOP))
		var off := maxf(absf(got.r - law.r), maxf(absf(got.g - law.g), absf(got.b - law.b)))
		_check("the picture shows colour %d as calculated" % index, off < 0.03, "%s %s" % [got, law])
