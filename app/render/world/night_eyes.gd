## LGT-35: how eyes see at night. Below moonlight only the rods work. They see no colour, and hardly any red light, so a
## moonlit field turns grey with a trace of blue, while everything that a lamp lights keeps its colour.
##
## Each pixel is judged by its own light: its value on the screen divided by the exposure is a luminance. The change is a
## table of colours (33 x 33 x 33) that the tone mapping pass looks up, so it needs no pass of its own. It depends only on
## the exposure and is made anew when that has moved by a quarter of a stop. By day, below ON_EXPOSURE, it costs nothing.
## High and Mobile only: on Compatibility this lookup would need another pass and new versions of every shader.
##
## Rod share: Hunt (1995), as in Krawczyk (2007), eq. 4.7 and 4.15. Without the loss of sharpness: it would blur a distant
## aircraft that the pilot has to read.
extends RefCounted

const Atmosphere := preload("res://render/atmosphere.gd")
const SkyLight := preload("res://render/world/sky_light.gd")
const SkyState := preload("res://render/world/sky_state.gd")

const SIZE := 33 # with 17 the darkest colours, which are the night, kept a third too much of their colour
const ROD_HALF := 0.04 # cd/m2 at which rods and cones count the same
const ROD_SEES := Vector3(0.03, 0.77, 0.20) # of red, green and blue light (estimate from the rods' curve); 1 together, so grey stays as bright
const ROD_TINT := Vector3(0.88, 1.0, 1.30) # Krawczyk has 1.05, 0.97, 1.27, which looks violet on a dark sky
## What a lamp lights keeps its colour. The luminance alone does not tell, because a lamp is drawn no brighter than white
## and weaker than it is. So a pixel counts as lit by a lamp from this level on the screen,
const LAMP_LEVEL := Vector2(0.25, 0.7)
## and when it has this little blue against its strongest colour: moon and sky are bluish, lamps are not. Strong paint also
## passes, so the pilot can still read a red wing.
const LAMP_BLUE := Vector2(0.45, 0.15)
const ON_EXPOSURE := 32.0 # here even the darkest shadows keep 98% of their colour
const STEPS_PER_STOP := 4.0
## Settings -> Graphics -> Night vision.
const CHOICES := {"off": 0.0, "light": 0.5, "full": 1.0}

static var strength := 1.0
static var _seen: WeakRef # the Environment of the last call to follow()
static var _texture: ImageTexture3D
static var _made := {} # {step, strength} of the table in _texture
static var _next := {} # the same for the one being made
static var _task := -1
static var _ticket := 0 # of the table being made
static var _slices: Array[Image] = []


static func supported() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"


## Share of the rods in seeing something of `luminance` cd/m2.
static func rods(luminance: float) -> float:
	return ROD_HALF / (ROD_HALF + maxf(luminance, 0.0))


## A colour on the screen (sRGB) as night-adapted eyes see it.
static func seen(colour: Color, exposure: float, amount := 1.0) -> Color:
	var light := colour.srgb_to_linear()
	var luminance := light.get_luminance() / exposure * SkyState.LUX_PER_UNIT / PI
	var lamp := smoothstep(LAMP_LEVEL.x, LAMP_LEVEL.y, maxf(colour.r, maxf(colour.g, colour.b)))
	lamp = maxf(lamp, 1.0 - smoothstep(LAMP_BLUE.y, LAMP_BLUE.x, light.b / maxf(light.r, maxf(light.g, maxf(light.b, 1e-6)))))
	var share := amount * rods(luminance) * (1.0 - lamp)
	var grey := light.r * ROD_SEES.x + light.g * ROD_SEES.y + light.b * ROD_SEES.z
	return light.lerp(Color(grey * ROD_TINT.x, grey * ROD_TINT.y, grey * ROD_TINT.z), share).clamp().linear_to_srgb()


## From Settings. Shown at once, also where no frame loop calls follow(), as on Home.
static func choose(amount: float) -> void:
	if strength != amount:
		strength = amount
		_again()


## Every frame, after the eye has adapted.
static func follow(environment: Environment) -> void:
	var first: bool = _seen == null or _seen.get_ref() != environment
	if first:
		_seen = weakref(environment)
	var on := strength > 0.0 and SkyLight.enabled and not Atmosphere.state.is_empty() \
		and environment.tonemap_exposure > ON_EXPOSURE and supported()
	if on:
		var wanted := {step = roundi(log(environment.tonemap_exposure) / log(2.0) * STEPS_PER_STOP), strength = strength}
		var fits := _fits(wanted)
		if not fits and (first or environment.adjustment_enabled):
			_wait() # a new world, a jump or another strength must look right at once
			_next = wanted
			_make(_exposure(wanted), strength)
			_store()
			fits = true
		elif wanted != _made and _task < 0:
			_next = wanted
			_ticket += 1
			_task = WorkerThreadPool.add_task(_work.bind(_exposure(wanted), strength, _ticket), false, "Night vision colours")
		on = fits # dusk is falling: the first table changes almost nothing, so it may come a few frames late
	if on and environment.adjustment_color_correction != _texture:
		environment.adjustment_color_correction = _texture
		# The engine reads the table half an entry too low, which turns shadows black. Its contrast step comes first
		# and is a plain mix with 0.5, so this value puts black on the first entry and white on the last.
		environment.adjustment_contrast = float(SIZE - 1) / SIZE
	if environment.adjustment_enabled != on:
		environment.adjustment_enabled = on


static func _exposure(table: Dictionary) -> float:
	return pow(2.0, table.step / STEPS_PER_STOP)


## Whether the table in use is near enough to go on with it for a few frames.
static func _fits(wanted: Dictionary) -> bool:
	return _made.get("strength") == wanted.strength and absi(int(wanted.step) - int(_made.step)) <= 2


static func _again() -> void:
	var environment := (_seen.get_ref() if _seen != null else null) as Environment
	if environment != null:
		follow(environment)


static func _work(exposure: float, amount: float, ticket: int) -> void:
	_make(exposure, amount)
	_done.call_deferred(ticket)


static func _done(ticket: int) -> void:
	if _task >= 0 and ticket == _ticket:
		_wait()
		_store()
		_again()


static func _wait() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _store() -> void:
	_made = _next
	if _texture == null:
		_texture = ImageTexture3D.new()
		_texture.create(Image.FORMAT_RGBA8, SIZE, SIZE, SIZE, false, _slices)
	else:
		_texture.update(_slices)


static func _make(exposure: float, amount: float) -> void:
	var slices: Array[Image] = []
	for b in SIZE:
		var slice := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		for g in SIZE:
			for r in SIZE:
				var colour := Color(r, g, b, SIZE - 1) / float(SIZE - 1)
				var strongest := maxf(colour.r, maxf(colour.g, colour.b))
				var lamp := strongest >= LAMP_LEVEL.y # as in seen(), which would return the same colour after more work
				slice.set_pixel(r, g, colour if lamp else seen(colour, exposure, amount))
		slices.append(slice)
	_slices = slices
