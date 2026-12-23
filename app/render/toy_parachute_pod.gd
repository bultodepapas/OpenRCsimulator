## TPD-12b: the pod under the carrier, with its shutters and packed toys. Two draws.
extends RefCounted

const Art := preload("res://render/toy_parachute_mesh.gd")
const Mount := preload("res://accessories/parachute/toy_parachute_mount.gd")
const Magnifier := preload("res://render/camera/magnifier.gd")

var node: Node3D
var opening := 0.0
var _body: ShaderMaterial
var _rolls: ShaderMaterial
var _loaded := Vector4(-1, -1, -1, -1)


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
	var stations := Vector4()
	var loaded := Vector4()
	var primary := PackedColorArray()
	var secondary := PackedColorArray()
	for i in 4:
		var spec: Dictionary = slots[mini(i, slots.size() - 1)]
		stations[i] = Mount.station(i, slots.size())
		loaded[i] = float(i < slots.size())
		primary.append(spec.primary)
		secondary.append(spec.secondary)
	_rolls.set_shader_parameter(&"stations", stations)
	_rolls.set_shader_parameter(&"primary", primary)
	_rolls.set_shader_parameter(&"secondary", secondary)
	load_slots(loaded)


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


func load_slots(loaded: Vector4) -> void:
	if loaded != _loaded:
		_loaded = loaded
		_rolls.set_shader_parameter(&"loaded", loaded)
