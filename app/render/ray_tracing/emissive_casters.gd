## VQ-RT-N2b (lane patch 0016): the aircraft's lit lamp bodies and LED tape glow in the ray-traced reflections
## (docs/plans/optional-ray-tracing.md §6.4 N2). While the engine-owned caster scene traces specular rays with hit colours,
## each lit lamp or strip of the NightKit is marked as an emission-only caster
## (RenderingServer.instance_set_openrc_rt_caster_emission): only specular rays meet it, so it casts no traced shadow and
## darkens no traced ambient light, and a reflection that meets it shows its emission.
##
## Which geometry: a kit child with meta `lighting_physical` (aircraft_lights.gd bulb/strip). Its surface 0 holds the
## camera-facing halo and the lit lens dome in one blend-add material, which the engine never traces (no shadow pass).
## What is traced is the opaque hardware: surface 1 of the same mesh (legacy installation), or the passive shell the
## fitted installation splits off (meta `passive_shell`, PassiveHardware/<name>). A bulb's hardware is its flange and
## the diffuser dome under the lens; a strip's is the tape and its LED packages. A lamp whose node and shell have no
## opaque surface (a factory lens reduced to its sprite) is not marked.
##
## Colour and energy repeat what the lens fragment writes (light_sprite, rgb_lamp, led_strip, rgb_strip gdshaders):
## light_color x min(radiance x flash gate, min(display_cap, 0.9) / exposure) x effect_gain, in scene-linear units,
## then x LENS_SHAPE (the lens's view-dependent shading, averaged) and x the share of the traced footprint that is lit
## lens (BULB_FILL, or a strip's LED packages over its tape), so the reflected flux is the lens's. Clock and exposure are
## the shader's own: `local_clock` / `local_exposure` where the material has them (RGB rigs), else ShaderClock.last_clock
## and Exposure.last (the `sim_clock` and `world_exposure` globals). The flash gate is LampWash.flash_on (reduced flashes
## included), visibility LampWash.shown (ALL / NAV / OFF, gates, the kit's own visibility). An RGB strip emits the mean
## of its pattern over STRIP_STATIONS stations along the tape (linear light, envelope included): one emission per strip.
##
## Cost: the kit is scanned at start and every RESCAN_FRAMES frames; per frame each entry reads its material, and the
## engine is called only when the 8-bit colour or the energy step (ENERGY_STEPS per octave) changes. At most
## MAX_EMITTERS marks, inside the engine's 32-entry emission table. Nothing runs, and nothing is allocated, while the
## controller does not ask for it. Main thread; rendering only: nothing here reads or writes the simulation.
extends RefCounted

const LampWash := preload("res://render/lighting/lamp_wash.gd")
const Projected := preload("res://render/projected_shadow.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const Exposure := preload("res://render/world/exposure.gd")

const EMISSION := &"instance_set_openrc_rt_caster_emission"
const MARK := &"instance_set_openrc_rt_caster"
## The engine's emission status (patch 0016), reported by describe().
const STATUS_KEYS: Array[String] = ["max_emissions", "emission_active", "emission_slots", "emission_instances",
	"emission_tlas_instances", "emission_only_instances", "emission_dropped"]
const NIGHT_KIT := ^"NightKit"
const RESCAN_FRAMES := 120
## Marks at most (the stock kit has 6 lamps and 5 strips); the engine's table holds 32 distinct emissions.
const MAX_EMITTERS := 24
## The lens shaders' cap of a resolved lens: min(display_cap, 0.9) / exposure.
const LENS_CAP := 0.9
## Mean of the lens shading 0.4 + 0.6 sqrt(cos) over a visible hemisphere, weighted by projected area.
const LENS_SHAPE := 0.88
## Lit lens dome (radius 0.42 size) over the bulb's traced flange (radius 0.54 size), aircraft_lights.gd bulb.
const BULB_FILL := (0.42 * 0.42) / (0.54 * 0.54)
## aircraft_lights.gd strip: LED package radius min(width x 0.24, 3.2 mm).
const LED_RADIUS_SHARE := 0.24
const LED_MAX_RADIUS_M := 0.0032
const STRIP_STATIONS := 16
## Energy steps per doubling: an update needs a change of about 4.4 %.
const ENERGY_STEPS := 16.0
const _OFF := Vector4i(-1, -1, -1, -1)

## (method: StringName, arguments: Array) -> Variant; the controller's `_engine`.
var engine: Callable
## (node: GeometryInstance3D) -> bool: already a caster of the engine scene (engine_scene.gd is_marked); never taken.
var excluded: Callable
## Emission calls and marks applied since creation, for describe() and tests.
var updates := 0
var marks_applied := 0
var _kit: WeakRef = null
var _rescan_in := 0
## {lamp: WeakRef (reads), target: WeakRef (marked), strip: bool, fill: float}
var _entries: Array[Dictionary] = []
## target instance id -> {target: WeakRef, base: RID, key: Vector4i, name: String}
var _marks := {}
var _wanted := false


## One frame. `wanted`: the engine scene traces specular rays with hit colours now. Marks, updates or unmarks the lit
## lamps and strips of `model`'s NightKit; without it, or not wanted, removes every mark.
func update(model: Node3D, wanted: bool) -> void:
	_wanted = wanted
	var kit: Node3D = null
	if wanted and is_instance_valid(model) and model.is_inside_tree():
		kit = model.get_node_or_null(NIGHT_KIT) as Node3D
	if kit == null:
		clear()
		return
	_rescan_in -= 1
	if _kit == null or _kit.get_ref() != kit or _rescan_in <= 0:
		_scan(kit)
	var clock := ShaderClock.last_clock
	var exposure := Exposure.last
	for entry: Dictionary in _entries:
		_apply(entry, kit, clock, exposure)


## Removes every mark (emission cleared, emission-only and caster mark off) and forgets the kit.
func clear() -> void:
	if _marks.is_empty() and _entries.is_empty() and _kit == null:
		return
	for id: int in _marks.keys():
		_unmark(id)
	_entries.clear()
	_kit = null
	_rescan_in = 0


func marked_nodes() -> Array[GeometryInstance3D]:
	var nodes: Array[GeometryInstance3D] = []
	for id: int in _marks:
		var node := (_marks[id].target as WeakRef).get_ref() as GeometryInstance3D
		if node != null:
			nodes.append(node)
	return nodes


func describe(status: Dictionary) -> Dictionary:
	var emitting := 0
	var names: Array[String] = []
	for id: int in _marks:
		emitting += 1 if _marks[id].key != _OFF else 0
		names.append(str(_marks[id].name))
	names.sort()
	var engine_status := {}
	for key: String in STATUS_KEYS:
		if status.has(key):
			engine_status[key] = status[key]
	return {"api": true, "wanted": _wanted, "entries": _entries.size(), "marked": _marks.size(), "emitting": emitting,
		"updates": updates, "marks_applied": marks_applied, "names": names, "status": engine_status}


## The kit's physical lamps and strips with traced hardware, up to MAX_EMITTERS; marks of others are removed.
func _scan(kit: Node3D) -> void:
	_kit = weakref(kit)
	_rescan_in = RESCAN_FRAMES
	_entries.clear()
	var kept := {}
	for child: Node in kit.get_children():
		if _entries.size() >= MAX_EMITTERS:
			break
		var lamp := child as MeshInstance3D
		if lamp == null or not bool(lamp.get_meta("lighting_physical", false)):
			continue
		var target := lamp
		if lamp.has_meta("passive_shell"):
			var shell: Variant = lamp.get_meta("passive_shell")
			target = (shell as WeakRef).get_ref() as MeshInstance3D if shell is WeakRef else null
		if target == null or not traced_hardware(target) or (excluded.is_valid() and bool(excluded.call(target))):
			continue
		var strip := lamp.has_meta("lighting_centerline")
		_entries.append({"lamp": weakref(lamp), "target": weakref(target), "strip": strip,
			"fill": strip_fill(lamp) if strip else BULB_FILL})
		kept[target.get_instance_id()] = true
	for id: int in _marks.keys():
		if not kept.has(id):
			_unmark(id)


## Whether `node` has a surface the engine traces (an opaque material: the shadow pass draws it).
static func traced_hardware(node: MeshInstance3D) -> bool:
	if node.mesh == null:
		return false
	for surface in node.mesh.get_surface_count():
		if Projected.surface_casts(node, surface):
			return true
	return false


## The LED packages' share of a strip's tape area, from the strip's metas (aircraft_lights.gd strip).
static func strip_fill(strip: Node3D) -> float:
	var width := float(strip.get_meta("lighting_width_m", 0.015))
	var count := int(strip.get_meta("lighting_led_count", 0))
	var line: Variant = strip.get_meta("lighting_centerline", PackedVector3Array())
	var length := 0.0
	if line is PackedVector3Array:
		for i in range(1, (line as PackedVector3Array).size()):
			length += (line as PackedVector3Array)[i - 1].distance_to((line as PackedVector3Array)[i])
	if width <= 0.0 or length <= 0.0 or count <= 0:
		return 1.0
	var radius := minf(width * LED_RADIUS_SHARE, LED_MAX_RADIUS_M)
	return clampf(float(count) * PI * radius * radius / (length * width), 0.0, 1.0)


func _apply(entry: Dictionary, kit: Node3D, clock: float, exposure: float) -> void:
	var lamp := (entry.lamp as WeakRef).get_ref() as MeshInstance3D
	var target := (entry.target as WeakRef).get_ref() as MeshInstance3D
	if target == null:
		_rescan_in = 0
		return
	var id := target.get_instance_id()
	if lamp == null or not LampWash.shown(lamp, kit) or not target.is_visible_in_tree():
		_unmark(id)
		return
	var material := lamp.get_active_material(0) as ShaderMaterial
	var radiance := Color.BLACK
	if material != null:
		radiance = strip_radiance(material, exposure) if bool(entry.strip) else lamp_radiance(material, clock, exposure)
	var linear := Color(radiance.r, radiance.g, radiance.b) * (LENS_SHAPE * float(entry.fill))
	var key := emission_key(linear, exposure)
	var base := target.mesh.get_rid() if target.mesh != null else RID()
	var known: Variant = _marks.get(id)
	if known == null or (known as Dictionary).base != base:
		engine.call(MARK, [target.get_instance(), true])
		marks_applied += 1
		if known == null:
			known = {"target": weakref(target), "base": base, "key": _OFF, "name": str(lamp.name)}
			_marks[id] = known
			_send(target, key)
			known.key = key
			return
		known.base = base # the engine dropped the caster mark with the old base; the emission stayed
	if key != known.key:
		_send(target, key)
		known.key = key


## The emission call for `key`: the colour and energy it encodes, emission-only.
func _send(target: GeometryInstance3D, key: Vector4i) -> void:
	updates += 1
	if key == _OFF:
		engine.call(EMISSION, [target.get_instance(), Color.BLACK, 0.0, true])
		return
	engine.call(EMISSION, [target.get_instance(), Color8(key.x, key.y, key.z), pow(2.0, float(key.w) / ENERGY_STEPS), true])


func _unmark(id: int) -> void:
	var known: Variant = _marks.get(id)
	if known == null:
		return
	_marks.erase(id)
	var node := (known.target as WeakRef).get_ref() as GeometryInstance3D
	if node == null:
		return # a freed node's instance is gone with it
	updates += 1
	engine.call(EMISSION, [node.get_instance(), Color.BLACK, 0.0, false])
	engine.call(MARK, [node.get_instance(), false])


## The quantized emission of a scene-linear radiance: 8-bit sRGB of its hue at full brightness and the energy step of
## its brightest channel; _OFF for none.
static func emission_key(linear: Color, exposure := 1.0) -> Vector4i:
	var peak := maxf(linear.r, maxf(linear.g, linear.b))
	# A moonless flight can have unit storage gain and high final exposure.
	# Reject only light negligible in both. Keep the key in scene units so
	# patch 0016 still applies the camera multiplier exactly once.
	if not (peak * maxf(Exposure.stored, exposure) > 1e-6) or not is_finite(peak):
		return _OFF
	var hue := Color(maxf(linear.r, 0.0) / peak, maxf(linear.g, 0.0) / peak, maxf(linear.b, 0.0) / peak).linear_to_srgb()
	return Vector4i(roundi(hue.r * 255.0), roundi(hue.g * 255.0), roundi(hue.b * 255.0), roundi(log(peak) / log(2.0) * ENERGY_STEPS))


## The linear colour x energy a lamp's lens writes now (light_sprite / rgb_lamp gdshader), without its shading.
static func lamp_radiance(material: ShaderMaterial, clock: float, exposure: float) -> Color:
	var lamp_clock := _number(material.get_shader_parameter("local_clock"), clock)
	var lamp_exposure := _number(material.get_shader_parameter("local_exposure"), exposure)
	var gate := LampWash.flash_on(material.get_shader_parameter("flash"), lamp_clock)
	var cap := minf(_number(material.get_shader_parameter("display_cap"), 1.5), LENS_CAP) / maxf(lamp_exposure, 0.001)
	var value := minf(maxf(_number(material.get_shader_parameter("radiance"), 2.0) * gate, 0.0), cap) \
		* maxf(_number(material.get_shader_parameter("effect_gain"), 1.0), 0.0)
	return _color(material.get_shader_parameter("light_color")).srgb_to_linear() * value


## The linear colour x energy a strip's LEDs write now (led_strip / rgb_strip gdshader), averaged along the tape.
static func strip_radiance(material: ShaderMaterial, exposure: float) -> Color:
	var strip_exposure := _number(material.get_shader_parameter("local_exposure"), exposure)
	var cap := minf(_number(material.get_shader_parameter("display_cap"), 2.0), LENS_CAP) / maxf(strip_exposure, 0.001)
	var value := minf(maxf(_number(material.get_shader_parameter("radiance"), 1.0), 0.0), cap) \
		* maxf(_number(material.get_shader_parameter("effect_gain"), 1.0), 0.0)
	var settings: Variant = material.get_shader_parameter("pattern_settings")
	if settings is Vector4:
		return pattern_mean(material) * value
	return _color(material.get_shader_parameter("light_color")).srgb_to_linear() * value


## rgb_patterns.gdshaderinc lighting_pattern, rgb x envelope in linear light, averaged over STRIP_STATIONS stations of
## the strip's arc (one station for the patterns that are uniform along it). Segments are read at the station centres.
static func pattern_mean(material: ShaderMaterial) -> Color:
	var settings: Vector4 = material.get_shader_parameter("pattern_settings")
	var extras_value: Variant = material.get_shader_parameter("pattern_extras")
	var extras: Vector4 = extras_value if extras_value is Vector4 else Vector4(1.0, 0.0, 0.0, 0.0)
	var palette_value: Variant = material.get_shader_parameter("palette")
	var pattern := int(settings.x + 0.5)
	var count := clampi(int(settings.y + 0.5), 1, 8)
	var floor_level := clampf(settings.z, 0.0, 1.0)
	var duty := clampf(settings.w, 0.05, 0.95)
	var phase := fposmod(_number(material.get_shader_parameter("pattern_phase"), 0.0) + (0.0 if pattern == 6 else extras.z), 1.0)
	var direction := -1.0 if extras.y > 0.5 else 1.0
	var offset := extras.z if pattern == 6 else 0.0
	var stations := 1 if pattern <= 2 else STRIP_STATIONS
	var total := Color(0.0, 0.0, 0.0, 0.0)
	for k in stations:
		var spatial := fposmod((float(k) + 0.5) / float(stations) * direction + offset, 1.0)
		var base := _palette(palette_value, 0)
		var result := base
		var envelope := 1.0
		match pattern:
			1:
				envelope = floor_level + (1.0 - floor_level) * (0.5 - 0.5 * cos(TAU * phase))
			2:
				var edge := minf(0.08, duty * 0.25)
				var on := smoothstep(0.0, edge, phase) * (1.0 - smoothstep(maxf(0.0, duty - edge), duty, phase))
				envelope = floor_level + (1.0 - floor_level) * on
			3:
				var distance := absf(fposmod(spatial - phase + 0.5, 1.0) - 0.5)
				var half_width := maxf(0.04, duty * 0.5)
				var band := 1.0 - smoothstep(half_width - 0.04, half_width + 0.04, distance)
				result = base.lerp(_palette(palette_value, mini(1, count - 1)), band)
				envelope = floor_level + (1.0 - floor_level) * band
			4:
				result = _palette_at(palette_value, spatial - phase, count)
			5:
				result = _palette_at(palette_value, spatial + phase, count)
			6:
				var segments := clampf(extras.x, 1.0, 256.0)
				result = _palette(palette_value, posmod(int(floor(spatial * segments)), count))
				envelope = floor_level + (1.0 - floor_level) * duty
		total += result * envelope
	return Color(total.r / stations, total.g / stations, total.b / stations)


static func _palette_at(palette: Variant, t: float, count: int) -> Color:
	var position := fposmod(t, 1.0) * float(count)
	var index := int(floor(position))
	return _palette(palette, index).lerp(_palette(palette, (index + 1) % count), smoothstep(0.0, 1.0, position - float(index)))


## Linear palette entry `index` of the shader's sRGB `palette` uniform (PackedVector4Array or Array).
static func _palette(palette: Variant, index: int) -> Color:
	var value: Variant = null
	if (palette is PackedVector4Array or palette is Array) and index < palette.size():
		value = palette[clampi(index, 0, 7)]
	if value is Vector4:
		return Color((value as Vector4).x, (value as Vector4).y, (value as Vector4).z).srgb_to_linear()
	if value is Color:
		return Color((value as Color).r, (value as Color).g, (value as Color).b).srgb_to_linear()
	return Color.WHITE


static func _color(value: Variant) -> Color:
	return Color((value as Color).r, (value as Color).g, (value as Color).b) if value is Color else Color.WHITE


static func _number(value: Variant, fallback: float) -> float:
	return float(value) if (value is float or value is int) and is_finite(float(value)) else fallback
