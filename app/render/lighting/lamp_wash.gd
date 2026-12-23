extends RefCounted
## FW-RGB-18C lamp wash: one small shadowless OmniLight3D per aircraft, lit by its navigation lamps and strobes, so
## a strobe flash and the navigation colours reach the airframe and the ground below a low aircraft.
## Rendering only: it reads the NightKit's lamp nodes and their materials on the displayed clock and never reads
## simulation state. Grant accounting stays with the owner (LightingVfx for configured profiles; the player's
## stock kit owns its single light). This file is deliberately outside the hashed presentation-source inventory.

const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
const LampTable := preload("res://render/lighting/lamp_table.gd")

const NAME := "lamp_wash"
const RANGE_M := 3.0 # spill's 2.7 m plus enough to reach the ground under a low aircraft
## The spill distance fade (LightingVfx SPILL_*; test_lighting_lamp_wash checks they agree).
const FULL_DISTANCE_M := 20.0
const OFF_DISTANCE_M := 40.0
const SPECULAR := 0.35
const MAX_EMISSION := 2.0 # two nominal strobes flashing; bounds the summed weight like spill's brightness range
const CLEARANCE_M := 0.03 # clears a ~21 mm bulb dome; spill clears half a 15 mm tape
const REFERENCE_RADIANCE := 2.5 # NightKit LED_RADIANCE: a nominal bulb has weight 1 × its class weight
const MIN_NORMAL_COHERENCE := 0.25
## Lamp name → class weight. A strobe flash is the full term; a steady navigation lamp a low steady term.
const LAMPS := {"strobe_left": 1.0, "strobe_right": 1.0, "strobe_dorsal": 1.0, "strobe_ventral": 1.0,
	"nav_left": 0.15, "nav_right": 0.15, "nav_tail": 0.15}
const DEFAULT_GROUPS := ["navigation", "strobe", "landing", "orientation"]

## Every lamp and LED strip on an aircraft (LGT-11), before its own brightness.
static var spill_lamp := LampTable.lamp("aircraft_spill")

var light: OmniLight3D
var lamps: Array[Dictionary] = []
var wants := false
var slot_free := false
var updates := 0
var _root: Node3D
var _kit: Node3D
var _seconds := -1.0
var _cap := 0.0
var _fade := 0.0
var _gain := 1.0


# --- Pure helpers ---------------------------------------------------------------------------------------------------

## The kit's own navigation lamps and strobes, resolved once. Unsupported groups never feed the wash.
static func collect(kit: Node3D) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if kit == null or not is_instance_valid(kit):
		return result
	var supported: Array = kit.get_meta("supported_light_groups", DEFAULT_GROUPS)
	for lamp_name: String in LAMPS:
		if not supported.has("strobe" if lamp_name.begins_with("strobe_") else "navigation"):
			continue
		var lamp := kit.get_node_or_null(NodePath(lamp_name)) as MeshInstance3D
		if lamp != null and lamp.mesh != null and lamp.mesh.get_surface_count() > 0:
			result.append({"node": lamp, "weight": float(LAMPS[lamp_name])})
	return result


## A lamp's `flash` output at `seconds` (0-1), the gate of rgb_lamp.gdshader and light_sprite.gdshader: hard strobe
## pulses (w = 1) are 1 or 0; a soft beacon (w = 2: period, rise, fall) swells and fades. Reduced flashes leave the
## lamp steady exactly as the bulb does.
static func flash_on(flash_value: Variant, seconds: float) -> float:
	if not flash_value is Vector4 or LightingPolicy.reduced_flashes:
		return 1.0
	var flash: Vector4 = flash_value
	if flash.w <= 0.5 or flash.x <= 0.0:
		return 1.0
	var t := fmod(maxf(seconds, 0.0), flash.x)
	if flash.w > 1.5:
		return smoothstep(0.0, flash.y, t) if t < flash.y else 1.0 - smoothstep(flash.y, flash.y + flash.z, t)
	return 1.0 if t < flash.y or (flash.z > 0.0 and t >= flash.z and t < flash.z + flash.y) else 0.0


## LightingVfx's spill fade by camera distance; Low quality lights nothing.
static func distance_fade(distance_m: float) -> float:
	if LightingPolicy.quality == "low" or not is_finite(distance_m):
		return 0.0
	var t := clampf((maxf(distance_m, 0.0) - FULL_DISTANCE_M) / (OFF_DISTANCE_M - FULL_DISTANCE_M), 0.0, 1.0)
	return 1.0 - t * t * (3.0 - 2.0 * t)


## The energy of a spill light of normal brightness at the displayed exposure.
static func spill_energy(exposure: float) -> float:
	return spill_lamp.energy(exposure if is_finite(exposure) else 1.0)


static func shown(lamp: MeshInstance3D, kit: Node3D) -> bool:
	return lamp.get_parent() == kit and lamp.is_visible_in_tree() and bool(lamp.get_meta("gate_open", true))


## Owner references may hold freed nodes, so the liveness helpers take untyped arguments.
static func has_shown_lamp(kit: Variant, lamp_bindings: Array[Dictionary]) -> bool:
	if not is_instance_valid(kit):
		return false
	for binding: Dictionary in lamp_bindings:
		var lamp: MeshInstance3D = binding.node if is_instance_valid(binding.node) else null
		if lamp != null and shown(lamp, kit):
			return true
	return false


static func kit_live(root: Variant, kit: Variant) -> bool:
	if not is_instance_valid(root) or not is_instance_valid(kit) or not root is Node3D or not kit is Node3D:
		return false
	var root_node: Node3D = root
	var kit_node: Node3D = kit
	return root_node.is_inside_tree() and kit_node.is_inside_tree() and root_node.is_ancestor_of(kit_node) \
		and kit_node.is_visible_in_tree()


static func light_live(wash: Variant, root: Variant, kit: Variant) -> bool:
	if not is_instance_valid(wash) or not wash is OmniLight3D or not kit_live(root, kit):
		return false
	var wash_node: OmniLight3D = wash
	var kit_node: Node3D = kit
	return wash_node.get_parent() == kit_node and wash_node.is_inside_tree() \
		and wash_node.get_world_3d() == kit_node.get_world_3d()


static func create(kit: Node3D) -> OmniLight3D:
	if kit == null or not is_instance_valid(kit):
		return null
	var wash := OmniLight3D.new()
	wash.name = NAME
	wash.light_energy = 0.0
	wash.omni_range = RANGE_M
	spill_lamp.apply_falloff(wash)
	wash.shadow_enabled = false
	wash.light_specular = SPECULAR
	wash.visible = false
	wash.set_disable_scale(true)
	# Like spill: a wreck duplicate copies the kit's hardware without a second, unowned light.
	kit.add_child(wash, false, Node.INTERNAL_MODE_BACK)
	return wash


## Writes the emission-weighted position, colour and energy of the shown lamps into `wash` (a child of `kit`).
## `cap` is the energy of a nominal lamp (spill_energy), `fade` the distance fade, `gain` applies to lamps without an `effect_gain` uniform.
## Returns false only when the kit transform cannot place the light; zero emission keeps a dark light.
static func evaluate(wash: OmniLight3D, kit: Node3D, lamp_bindings: Array[Dictionary], seconds: float, cap: float,
		fade: float, gain := 1.0) -> bool:
	var weight_sum := 0.0
	var position_sum := Vector3.ZERO
	var normal_sum := Vector3.ZERO
	var linear_sum := Vector3.ZERO
	for binding: Dictionary in lamp_bindings:
		var lamp: MeshInstance3D = binding.node if is_instance_valid(binding.node) else null
		if lamp == null or not shown(lamp, kit):
			continue
		var material := lamp.get_surface_override_material(0) as ShaderMaterial
		if material == null and lamp.mesh != null and lamp.mesh.get_surface_count() > 0:
			material = lamp.mesh.surface_get_material(0) as ShaderMaterial
		if material == null:
			continue
		var gain_value: Variant = material.get_shader_parameter("effect_gain")
		var lamp_gain := clampf(float(gain_value), 0.0, 8.0) if (gain_value is float or gain_value is int) else gain
		var radiance_value: Variant = material.get_shader_parameter("radiance")
		var radiance := clampf(float(radiance_value), 0.0, 100.0) if (radiance_value is float or radiance_value is int) \
			else REFERENCE_RADIANCE
		var weight := float(binding.weight) * flash_on(material.get_shader_parameter("flash"), seconds) \
			* lamp_gain * radiance / REFERENCE_RADIANCE
		var lamp_transform := lamp.transform
		if weight <= 0.0 or not is_finite(weight) or not lamp_transform.is_finite():
			continue
		var color_value: Variant = material.get_shader_parameter("light_color")
		var lamp_color: Color = color_value if color_value is Color else Color.WHITE
		var linear := lamp_color.srgb_to_linear()
		weight_sum += weight
		position_sum += lamp_transform.origin * weight
		linear_sum += Vector3(linear.r, linear.g, linear.b) * weight
		var lamp_normal := lamp_transform.basis.y
		if lamp_normal.length_squared() > 0.000001:
			normal_sum += lamp_normal.normalized() * weight
	if weight_sum <= 0.0:
		if wash.light_energy != 0.0: wash.light_energy = 0.0 # between flashes with no steady lamp
		return true
	var kit_basis := kit.global_transform.basis
	if not kit_basis.is_finite() or absf(kit_basis.determinant()) < 0.000000000001:
		wash.light_energy = 0.0
		return false
	# Opposite tips cancel: an incoherent mean normal pushes the wash down, toward the ground below the aircraft.
	var normal := normal_sum / weight_sum
	if not normal.is_finite() or normal.length() < MIN_NORMAL_COHERENCE:
		normal = Vector3.DOWN
	# Inverse transpose: a world-space clearance along the transformed normal, under any kit scale.
	var inverse_basis := kit_basis.inverse()
	var outward := inverse_basis.transposed() * normal.normalized()
	var outward_length := outward.length()
	if not outward.is_finite() or outward_length < 0.000001:
		wash.light_energy = 0.0
		return false
	var local_position := position_sum / weight_sum + inverse_basis * (outward * (CLEARANCE_M / outward_length))
	if not local_position.is_finite():
		wash.light_energy = 0.0
		return false
	if wash.position != local_position:
		wash.position = local_position
	var mean := linear_sum / weight_sum
	var color := Color(mean.x, mean.y, mean.z).linear_to_srgb()
	if wash.light_color != color:
		wash.light_color = color
	wash.light_energy = cap * minf(weight_sum, MAX_EMISSION) * fade
	return true


# --- Owner state: one wash for one kit ------------------------------------------------------------------------------

func bind(root: Node3D, kit: Node3D) -> void:
	release()
	_root = root
	_kit = kit
	lamps = collect(kit)


## Recompute whether the lamps are lit (ALL/NAV, gain, the owner's quality/distance gate, a shown lamp).
func set_wanted(mode: String, gain: float, gate_open: bool) -> void:
	wants = gate_open and not lamps.is_empty() and mode != "off" and gain > 0.0 and is_instance_valid(_kit) \
		and _kit.visible and has_shown_lamp(_kit, lamps)
	_gain = gain
	if not wants and is_instance_valid(light) and light.light_energy != 0.0:
		light.light_energy = 0.0


## One evaluation per owner advance, and only while the light is shown.
func advance(mode: String, gain: float, seconds: float, cap: float, fade: float) -> void:
	_seconds = seconds
	_cap = cap
	_fade = fade
	set_wanted(mode, gain, fade > 0.0)
	if wants and is_instance_valid(light) and light.visible:
		updates += 1
		if not light_live(light, _root, _kit) or not evaluate(light, _kit, lamps, _seconds, _cap, _fade, _gain):
			wants = false


## Whether the owner should request one light for the wash this frame.
func requests() -> bool:
	return wants and _seconds >= 0.0 and kit_live(_root, _kit) and (not is_instance_valid(light) or light_live(light, _root, _kit))


## Apply the owner's decision: `available` is true when a grant is left for the wash. A newly shown wash is evaluated
## on the last advanced clock before it can be drawn. Returns true while the wash is shown (uses the grant).
func apply(available: bool) -> bool:
	slot_free = wants and available and _seconds >= 0.0 and kit_live(_root, _kit)
	if not is_instance_valid(light):
		return false
	var show := slot_free and light_live(light, _root, _kit)
	if show and not light.visible:
		updates += 1
		show = evaluate(light, _kit, lamps, _seconds, _cap, _fade, _gain)
	light.visible = show
	return show


## Create the node in the owner's advance (never inside a grant callback). Returns true when it was created.
func ensure_node() -> bool:
	if not slot_free or is_instance_valid(light):
		return false
	light = create(_kit)
	return light != null


## The player's stock kit (no lighting rig): it owns this single light, so no scene grant is involved. The kit's
## visibility carries OFF/AUTO-daylight and the crash hand-over; nothing is evaluated or allocated while it is hidden.
func drive(root: Variant, kit_value: Variant, seconds: float, exposure: float, distance_m: float) -> void:
	if not is_instance_valid(kit_value) or not kit_value is Node3D or not (kit_value as Node3D).is_visible_in_tree() \
			or LightingPolicy.quality == "low" or not is_instance_valid(root) or not root is Node3D:
		hide()
		return
	var kit: Node3D = kit_value
	if kit != _kit or root != _root:
		bind(root, kit)
	advance(str(kit.get_meta("mode", "all")), 1.0, seconds, spill_energy(exposure), distance_fade(distance_m))
	apply(true)
	if ensure_node():
		apply(true)


func hide() -> void:
	if is_instance_valid(light) and light.visible:
		light.visible = false
		light.light_energy = 0.0
	wants = false
	slot_free = false


## Frees the owned node (if it still exists) and forgets the kit.
func release(defer_node_free := false) -> void:
	if is_instance_valid(light):
		light.visible = false
		if defer_node_free:
			light.queue_free()
		else:
			light.free()
	light = null
	if _kit == null and lamps.is_empty():
		return
	lamps.clear()
	_root = null
	_kit = null
	wants = false
	slot_free = false
	_seconds = -1.0


func info() -> Dictionary:
	return {"allocated": 1 if is_instance_valid(light) else 0, "visible": is_instance_valid(light) and light.visible,
		"updates": updates}
