## TPD-19a. At night a lit toy lights what is under it once it is close. One lamp per toy, up to a number that the Scene
## lights level sets, in Forward+ only: there a lamp takes no place from an aircraft or field lamp.
extends RefCounted

const LampTable := preload("res://render/lighting/lamp_table.gd")
const Detail := preload("res://render/lighting/scene_light_policy.gd")
const COLOR := Color("ffc472")
const REACH_M := 5.0
const NEAR_GROUND_M := 6.0
const LAMP_UP_M := 0.25 # the lantern hangs over the toy's head
const FLASH := 2.0 # a beacon's flash on the ground, against the lantern
const FLASH_DIMS := 0.85 # how far the lantern steps back meanwhile, so the colour stays pure
## Lamps by Scene lights level; 0 is Automatic.
const LAMPS: Array[int] = [4, 0, 2, 4, 8, 12]

var _lamp: LampTable.Lamp
var _lights: Array[OmniLight3D] = []
var _toys := PackedInt32Array() # the toy that each lamp belongs to, -1 when free


static func allowed() -> int:
	return LAMPS[clampi(Detail.level, 0, LAMPS.size() - 1)] if RenderingServer.get_current_rendering_method() == "forward_plus" else 0


## `heights` holds each toy's height over what is under it, INF for a toy that shows no lamp. `flashes` holds the linear
## light of each toy's beacon now, or nothing: the same lamp flashes in that colour.
func present(owner: Node3D, slots: Array, heights: PackedFloat64Array, night: float, exposure: float, flashes: Array[Vector3] = []) -> void:
	var most := allowed() if night > 0.0 else 0
	# A lamp stays with its toy while it is needed. Handing it to the lowest toy would flicker between two landed ones.
	for i in _toys.size():
		if i >= most or (_toys[i] >= 0 and heights[_toys[i]] >= NEAR_GROUND_M):
			_toys[i] = -1
	for toy in heights.size() if most > 0 else 0:
		if heights[toy] >= NEAR_GROUND_M or toy in _toys:
			continue
		var free := _toys.find(-1)
		if free < 0 and _toys.size() < most:
			free = _add(owner)
		if free < 0 or free >= most:
			break
		_toys[free] = toy
	for i in _lights.size():
		var toy := _toys[i]
		_lights[i].visible = toy >= 0
		if toy >= 0:
			_lights[i].global_position = slots[toy].position + Vector3(0, LAMP_UP_M, 0)
			var light := shine(flashes[toy] if toy < flashes.size() else Vector3.ZERO)
			var peak := maxf(light.x, maxf(light.y, light.z))
			_lights[i].light_color = Color(light.x / peak, light.y / peak, light.z / peak).linear_to_srgb()
			_lights[i].light_energy = _lamp.energy(exposure,
				peak * night * (1.0 - smoothstep(0.7 * NEAR_GROUND_M, NEAR_GROUND_M, heights[toy])))


## Linear light of one lamp: the warm lantern, or the beacon's colour while it flashes.
static func shine(flash: Vector3) -> Vector3:
	var warm := COLOR.srgb_to_linear()
	var strength := maxf(flash.x, maxf(flash.y, flash.z))
	return Vector3(warm.r, warm.g, warm.b) * (1.0 - FLASH_DIMS * strength) + flash * FLASH


func _add(owner: Node3D) -> int:
	if _lamp == null:
		_lamp = LampTable.lamp("toy_lantern")
	var light := OmniLight3D.new()
	light.name = "ToyLantern%d" % (_lights.size() + 1)
	light.omni_range = REACH_M
	light.shadow_enabled = false
	_lamp.apply_falloff(light)
	owner.add_child(light)
	_lights.append(light)
	_toys.append(-1)
	return _toys.size() - 1


func dispose() -> void:
	for light in _lights:
		if is_instance_valid(light):
			light.free()
	_lights.clear()
	_toys.clear()
