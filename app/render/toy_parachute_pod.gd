## TPD-12b: the pod under the carrier, with its shutters and packed toys. Two draws. Its four places show the next toy of
## each place; the others wait behind it.
extends RefCounted

const Art := preload("res://render/toy_parachute_mesh.gd")
const Mount := preload("res://accessories/parachute/toy_parachute_mount.gd")
const Magnifier := preload("res://render/camera/magnifier.gd")

var node: Node3D
var opening := 0.0
var _body: ShaderMaterial
var _rolls: ShaderMaterial
var _slots: Array
var _lamp := Vector3.ZERO
var _next := PackedInt32Array() # the toy shown in each place, -1 for none


func _init(art: Art, carrier: Node3D, mount_local: Vector3, slots: Array, pod_scale: float, filler: Vector2) -> void:
	node = Node3D.new()
	node.name = "ToyPod"
	node.position = mount_local
	node.scale = Vector3.ONE * pod_scale
	carrier.add_child(node)
	_body = _part(art, "Shell", "Pod")
	if filler != Vector2.ZERO:
		filler /= pod_scale
		_body.set_shader_parameter(&"filler", filler)
		var shell := node.get_node("Shell") as MeshInstance3D
		shell.custom_aabb.size.y += maxf(filler.x, filler.y)
	_rolls = _part(art, "Rolls", "Rolls")
	_rolls.set_shader_parameter(&"rolls", true)
	_slots = slots
	var stations := Vector4()
	for bay in Mount.BAYS:
		stations[bay] = Mount.station(bay, slots.size())
	_rolls.set_shader_parameter(&"stations", stations)
	var stowed := []
	stowed.resize(slots.size())
	stowed.fill(true)
	load_slots(stowed)


## The carrier's own shadow already covers the pod. Casting nothing also keeps it out of the traced aircraft.
func _part(art: Art, label: String, mesh: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = art.pod_shader
	material.set_shader_parameter(&"atlas", art.atlas)
	var piece := MeshInstance3D.new()
	piece.name = label
	piece.mesh = art.meshes[mesh]
	piece.material_override = material
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.layers |= Magnifier.LAYER
	# The mesh itself holds closed shutters and all rolls in the middle of the bay.
	piece.custom_aabb = AABB(Vector3(-0.056, -0.037, -0.110), Vector3(0.112, 0.079, 0.220))
	node.add_child(piece)
	return material


func slide(value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	if value != opening:
		opening = value
		_body.set_shader_parameter(&"door", value)


## `stowed` tells for each toy whether it is still in the pod.
func load_slots(stowed: Array) -> void:
	var next := PackedInt32Array([-1, -1, -1, -1])
	for i in range(stowed.size() - 1, -1, -1):
		if stowed[i]:
			next[i % Mount.BAYS] = i
	if next == _next:
		return
	_next = next
	var loaded := Vector4()
	var primary := PackedColorArray()
	var secondary := PackedColorArray()
	for bay in Mount.BAYS:
		loaded[bay] = float(next[bay] >= 0)
		var spec: Dictionary = _slots[maxi(next[bay], 0)]
		primary.append(spec.primary)
		secondary.append(spec.secondary)
	_rolls.set_shader_parameter(&"loaded", loaded)
	_rolls.set_shader_parameter(&"primary", primary)
	_rolls.set_shader_parameter(&"secondary", secondary)


## Linear light inside the bay, already divided by exposure.
func light(value: Vector3) -> void:
	if value != _lamp:
		_lamp = value
		_body.set_shader_parameter(&"lamp", value)
		_rolls.set_shader_parameter(&"lamp", value)
