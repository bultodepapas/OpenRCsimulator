## TPD-19a. At night the lowest lit toy lights the ground a little, once it is close to it. One lamp for all toys, and only
## where it cannot take a slot from an aircraft or field lamp: Forward+ at High scene lights or above.
extends RefCounted

const LampTable := preload("res://render/lighting/lamp_table.gd")
const Detail := preload("res://render/lighting/scene_light_policy.gd")
const COLOR := Color("ffc472")
const REACH_M := 4.0
const NEAR_GROUND_M := 6.0
const LAMP_UP_M := 0.25 # the lantern hangs over the toy's head

var _light: OmniLight3D
var _lamp: LampTable.Lamp


static func allowed() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus" and Detail.level >= 3


## `heights` holds each toy's height over what is under it, INF for a toy that shows no lamp.
func present(owner: Node3D, slots: Array, heights: PackedFloat64Array, night: float, exposure: float) -> void:
	var lowest := -1
	if night > 0.0 and allowed():
		for i in heights.size():
			if heights[i] < NEAR_GROUND_M and (lowest < 0 or heights[i] < heights[lowest]):
				lowest = i
	if lowest < 0:
		if _light != null:
			_light.visible = false
		return
	if _light == null:
		_lamp = LampTable.lamp("toy_lantern")
		_light = OmniLight3D.new()
		_light.name = "ToyLantern"
		_light.light_color = COLOR
		_light.omni_range = REACH_M
		_light.shadow_enabled = false
		_lamp.apply_falloff(_light)
		owner.add_child(_light)
	_light.visible = true
	_light.global_position = slots[lowest].position + Vector3(0, LAMP_UP_M, 0)
	_light.light_energy = _lamp.energy(exposure, night * (1.0 - smoothstep(0.7 * NEAR_GROUND_M, NEAR_GROUND_M, heights[lowest])))


func dispose() -> void:
	if is_instance_valid(_light):
		_light.free()
