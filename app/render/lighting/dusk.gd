## LGT-58: when lamps come on. One question for every lamp family: how far on is this group of lamps, with the sun at this
## height and under the selected sky card? As with a photocell, the answer follows the natural light on level ground, in lx.
## That light holds no lamps, flashes or passing clouds, so lamps cannot switch themselves off and a replay repeats it.
## Groups and their levels are data: "groups" in data/lighting/lamps.json. Presentation only.
extends RefCounted

const Atmosphere := preload("res://render/atmosphere.gd")
const LampTable := preload("res://render/lighting/lamp_table.gd")
const SkyState := Atmosphere.SkyState
const SkyLight := Atmosphere.SkyLight

## A sun above this counts as this high (the fixed Day's height), and one below LOWEST_DEG as that low.
const HIGHEST_DEG := 45
const LOWEST_DEG := -18

static var _groups := {} # name -> Vector2(lx where the lamps start, lx where they are fully on)
static var _card := {} # the sky card that _light belongs to
static var _light := {} # whole degree of sun height -> log of the lx on level ground


## How far on the lamps of `group` are: 0 dark … 1 fully on.
static func share(group: String, sun_elevation_deg: float) -> float:
	var levels := _levels(group)
	if levels.x <= 0.0 or not is_finite(sun_elevation_deg):
		return 0.0
	var light := _log_light(sun_elevation_deg)
	if levels.x <= levels.y:
		return 1.0 if light < log(levels.x) else 0.0
	return 1.0 - smoothstep(log(levels.y), log(levels.x), light)


## Height of the sun in the sky that `environment` draws, or `unknown`. The disc may be hidden behind clouds or below the
## horizon: its direction still counts.
static func sun_elevation_in(environment: Environment, unknown: float) -> float:
	var sky := environment.sky if environment != null else null
	var material := sky.sky_material as ShaderMaterial if sky != null else null
	if material == null:
		return unknown
	var direction: Variant = material.get_shader_parameter("disc_dir")
	if not direction is Vector3:
		direction = material.get_shader_parameter("sun_dir")
	return rad_to_deg(asin(clampf((direction as Vector3).normalized().y, -1.0, 1.0))) if direction is Vector3 else unknown


## Natural light on level ground, in lx, without the moon (0.3 lx at most: every lamp is on long before that counts).
static func daylight_lx(sun_elevation_deg: float) -> float:
	return exp(_log_light(sun_elevation_deg))


## The card in use. A caller that keeps an answer asks again when this is another dictionary (is_same).
static func card() -> Dictionary:
	return Atmosphere._appearance


## Between whole degrees the light follows a straight line in its logarithm.
static func _log_light(sun_elevation_deg: float) -> float:
	if not is_same(_card, card()):
		_card = card()
		_light = {}
	var at := clampf(sun_elevation_deg, LOWEST_DEG, HIGHEST_DEG)
	var low := floori(at)
	var from := _node(low)
	return from if at == low else lerpf(from, _node(low + 1), at - low)


static func _node(degrees: int) -> float:
	if _light.has(degrees):
		return _light[degrees]
	# The old light (OPENRC_NATURAL_LIGHT=off) has other lx values for the same hour. Lamps keep one timetable: natural light's.
	var natural := SkyLight.enabled
	SkyLight.enabled = true
	var now := SkyState.state({sun = {azimuth_deg = 270.0, elevation_deg = float(degrees)}, lst_deg = 0.0,
		moon = {azimuth_deg = 90.0, elevation_deg = -40.0, phase_angle_deg = 90.0, illuminated = 0.5}})
	var under := Atmosphere.card_light(now)
	SkyLight.enabled = natural
	var light := float(now.meter_direct) * float(under.sun) + float(now.meter_fill) * float(under.fill)
	_light[degrees] = log(maxf(light * LampTable.LUX_PER_UNIT, 1.0e-6))
	return _light[degrees]


static func _levels(group: String) -> Vector2:
	if _groups.is_empty():
		var loaded := parse(FileAccess.get_file_as_string(LampTable.PATH))
		for error: String in loaded.errors:
			push_error("%s: %s" % [LampTable.PATH, error])
		_groups = loaded.groups
	if not _groups.has(group):
		push_error("Lamp group '%s' is missing or invalid in %s" % [group, LampTable.PATH])
		_groups[group] = Vector2.ZERO # stays dark
	return _groups[group]


## {groups: {name: Vector2}, errors: [String]}. An invalid group is left out and named in `errors`.
static func parse(text: String) -> Dictionary:
	var out := {groups = {}, errors = []}
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary or data.get("format") != LampTable.FORMAT or not data.get("groups") is Dictionary:
		out.errors.append("no lamp groups in an %s file" % LampTable.FORMAT)
		return out
	for group: String in data.groups:
		var record: Variant = data.groups[group]
		if not record is Dictionary:
			out.errors.append("%s is not a record" % group)
			continue
		var before: int = out.errors.size()
		var starts := LampTable._quantity(record.get("starts_below"), "lx", "%s starts_below" % group, out.errors)
		var full := LampTable._quantity(record.get("full_below"), "lx", "%s full_below" % group, out.errors)
		if full > starts:
			out.errors.append("%s is fully on before it starts" % group)
		if out.errors.size() == before:
			out.groups[group] = Vector2(starts, full)
	return out
