## Home.5. The world stays parked at Home's snapshot time. Only the aircraft
## lamps run on the private 240 Hz preview clock, as in Workshop.
extends RefCounted

const AircraftLights := preload("res://render/world/aircraft_lights.gd")
const LampWash := preload("res://render/lighting/lamp_wash.gd")
const LightingVfx := preload("res://render/lighting/lighting_vfx.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const Lens := preload("res://ui/home_bench_lens.gdshader")
const PREVIEW_HZ := 240.0
# Relative to the resolved night lens. The existing spill budget caps
# illumination separately, even at the white pulse's peak.
const NAV_GAIN := 2.0
const FLASH_GAIN := 4.0

var kit: Node3D
var ticks := 0.0
var _lamps: Array[Dictionary] = []


## Home.6. Use the same physical mounts, grants and release path as the fitted
## flight rig. Home has steady stock tape and never needs a Workshop sequence.
class Navigation extends LightingVfx:
	# Only the nearby deck and gear need direct light. The longer flight
	# range also covers the ground below the shelf and distant scenery.
	const DECK_RANGE_M := 1.0
	# A pair of wing strips shares one diffuse pool. Keep the two local
	# maxima visible in the wing shadow without dyeing the whole deck.
	const WING_SHARE := 0.70
	var slots := 0

	static func tape_slots() -> int:
		if LightingPolicy.quality == "low" or not SceneLightPolicy.admits_detail(4):
			return 0
		if SceneLightPolicy.level == 0:
			return 2 if LightingPolicy.quality == "high" else 1
		return maxi(0, SceneLightPolicy.aircraft_spill_limit(LightingPolicy.quality) - 2)

	func _bind_navigation(source: Node3D) -> void:
		super._bind_navigation(source)
		slots = tape_slots()
		if slots == 0 or "orientation" not in source.get_meta("supported_light_groups", AircraftLights.GROUPS):
			return
		# Preserve both navigation apertures. One available light belongs on
		# the fuselage, never on just the first wing in the kit.
		if slots == 2:
			var left := _source("strip_left")
			var right := _source("strip_right")
			if not left.is_empty() and not right.is_empty():
				_attach(left)
				_attach(right)
		if _spills.is_empty():
			var belly := _source("strip_belly")
			if not belly.is_empty():
				_attach(belly)
		if not _spills.is_empty():
			# Request the fitted allowance only for this preview owner.
			_profile.installation = "fitted"

	func _source(id: String) -> Dictionary:
		var strip := _kit.get_node_or_null(NodePath(id)) as MeshInstance3D
		if strip == null or not strip.get_meta("lighting_physical", false) or strip.mesh == null \
				or not strip.has_meta("lighting_centerline") or strip.mesh.get_surface_count() == 0:
			return {}
		var material := strip.get_active_material(0) as ShaderMaterial
		if material == null or material.shader != AircraftLights.STRIP_SHADER \
				or _number_or(material.get_shader_parameter("radiance"), 0.0, 0.0, 1.0) <= 0.0:
			return {}
		var mount := _spill_mount(strip)
		if mount.is_empty():
			return {}
		var pose := strip.global_transform
		var aircraft := _root.global_transform
		if not pose.is_finite() or not aircraft.is_finite() or absf(pose.basis.determinant()) < 1e-12 \
				or absf(aircraft.basis.determinant()) < 1e-12:
			return {}
		# A long wing overhangs the narrow deck. Sample the inboard quarter
		# in aircraft coordinates. Authored strips follow a local host.
		var line: PackedVector3Array = strip.get_meta("lighting_centerline")
		if id != "strip_belly" and line.size() >= 3:
			var to_model := aircraft.affine_inverse() * pose
			var station := roundi((line.size() - 1) * 0.25)
			if absf((to_model * line[-1]).x) < absf((to_model * line[0]).x):
				station = line.size() - 1 - station
			mount.center = line[station]
			if strip.has_meta("lighting_surface_normals"):
				mount.face = strip.get_meta("lighting_surface_normals")[station]
		# The deck is horizontal. Match the attachment's normal transform
		# even for an authored host with rotation and nonuniform scale.
		var outward := pose.basis.inverse().transposed() * Vector3(mount.face)
		if not outward.is_finite() or outward.dot(Vector3.UP) >= 0.0:
			return {}
		# The light selector scores reach from the aircraft origin. Leave a
		# quarter of the range for falloff instead of spending two grants
		# on wide tips whose shadows would be rejected at the range limit.
		if strip.to_global(mount.center).distance_to(aircraft.origin) > DECK_RANGE_M * 0.75:
			return {}
		return {"strip": strip, "source_mesh_id": strip.mesh.get_instance_id(), "mount": mount,
			"color": material.get_shader_parameter("light_color")}

	func _attach(binding: Dictionary) -> void:
		var spot := SpotLight3D.new()
		spot.name = "strip_spill_" + str(binding.strip.name).trim_prefix("strip_")
		spot.spot_range = DECK_RANGE_M
		spot.spot_angle = 76.0
		spot.light_color = binding.color
		spot.light_specular = SPILL_SPECULAR
		spot.hide()
		spot.set_disable_scale(true)
		LampWash.spill_lamp.apply_falloff(spot)
		binding.strip.add_child(spot, false, Node.INTERNAL_MODE_BACK)
		binding.light = spot
		_spills.append(binding)

	func _sample_apertures() -> void:
		super._sample_apertures()
		# Only the tape may use the extra allowance. Keep the usual stock
		# priority for the tail when either wingtip is missing or dark.
		if _tail_source.is_empty():
			return
		var tips := 0
		for source: Dictionary in _tip_sources:
			if not source.strobe and not source.tail and source.power > 0.0:
				tips += 1
		if tips >= SPILL_LIMIT:
			_tail_source.power = 0.0

	func _refresh_scene_budget() -> void:
		# The pair sits higher and further outboard than the belly tape.
		var energy := LampWash.spill_energy(_tip_exposure) * _spill_fade
		if _spills.size() == 2:
			energy *= WING_SHARE
		for binding: Dictionary in _spills:
			if not is_instance_valid(binding.light):
				continue
			var active := _mode == "all" and _spill_fade > 0.0 and _update_spill_attachment(binding)
			binding.wants_visible = active
			binding.light.light_energy = energy if active else 0.0
		super._refresh_scene_budget()


func _init(source: Node3D) -> void:
	kit = source
	var groups: Dictionary = kit.get_meta("light_bindings", {})
	for group in ["navigation", "strobe"]:
		for node: Node in groups.get(group, []):
			var lamp := node as MeshInstance3D
			if not is_instance_valid(lamp) or not lamp.get_meta("lighting_physical", false) or lamp.material_override != null:
				continue
			var original := lamp.get_active_material(0) as ShaderMaterial
			if original == null or original.shader != AircraftLights.SPRITE_SHADER:
				continue
			# Surface zero already contains both the dome and the halo quad.
			# The opaque flange or passive shell remains the traced hardware.
			var lens := ShaderMaterial.new()
			lens.shader = Lens
			for key in [&"light_color", &"radiance", &"size_m", &"display_cap"]:
				lens.set_shader_parameter(key, original.get_shader_parameter(key))
			var flash: Variant = original.get_shader_parameter("flash")
			lens.set_shader_parameter(&"double_flash", group == "strobe" and flash is Vector4 and flash.w == 1.0)
			_lamps.append({"lamp": lamp, "lens": lens, "prior": lamp.get_surface_override_material(0),
				"flash": flash, "strobe": group == "strobe", "gain": -1.0})
			lamp.set_surface_override_material(0, lens)


## Apply the gate after the night exposure cap so the soft red beacon can fade.
## The shader, LightingVfx and EmissiveCasters all consume this same effect_gain.
func advance(delta: float) -> bool:
	ticks += maxf(delta, 0.0) * PREVIEW_HZ
	var seconds := floorf(ticks) / PREVIEW_HZ
	var changed := false
	for entry: Dictionary in _lamps:
		var gain := NAV_GAIN
		if entry.strobe:
			gain = 1.0 if Policy.reduced_flashes else FLASH_GAIN * LampWash.flash_on(entry.flash, seconds)
		if gain != entry.gain:
			entry.gain = gain
			entry.lens.set_shader_parameter(&"effect_gain", gain)
			changed = true
	return changed


func restore() -> void:
	for entry: Dictionary in _lamps:
		if is_instance_valid(entry.lamp) and entry.lamp.get_surface_override_material(0) == entry.lens:
			entry.lamp.set_surface_override_material(0, entry.prior)
	_lamps.clear()
