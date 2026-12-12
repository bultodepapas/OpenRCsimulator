## Fitted exterior finishes in pavilion-local metres. The structural cell casts the
## shadow and the existing slate roof owns this skin's placement and damage visibility.
extends RefCounted

const MeshKit := preload("res://scenery/mesh_kit.gd")
const WALL := Color.RED
const SLAB := Color.GREEN
const LINING := Color.BLUE
const PLINTH := Color.YELLOW


static func create() -> MeshInstance3D:
	var kit := MeshKit.new()
	# The plaster ends behind the corner boards, below the eave and above the drip course.
	_band(kit, 4.508, 3.008, 0.632, 2.844, WALL)
	_band(kit, 4.525, 3.025, 0.153, 0.449, PLINTH)
	# Exposed porch, rear ledge and two side strips around the solid walls.
	_paving(kit, -5.0, 5.0, -6.1, -3.02)
	_paving(kit, -5.0, 5.0, 3.02, 3.5)
	_paving(kit, -5.0, -4.52, -3.02, 3.02)
	_paving(kit, 4.52, 5.0, -3.02, 3.02)
	kit.quad(Vector3(-4.69, 2.575, -6.19), Vector3(4.69, 2.575, -6.19),
		Vector3(4.69, 2.905, -3.0), Vector3(-4.69, 2.905, -3.0), LINING)
	var material := ShaderMaterial.new()
	material.shader = preload("res://scenery/pavilion_finish.gdshader")
	material.set_shader_parameter("plaster", load("res://assets/landscape/clubhouse/white_plaster_02_packed.png"))
	material.set_shader_parameter("concrete", load("res://assets/landscape/pilot-station/Concrete034_1K-JPG_Color.jpg"))
	material.set_shader_parameter("concrete_normal", load("res://assets/landscape/pilot-station/Concrete034_1K-JPG_NormalGL.jpg"))
	material.set_shader_parameter("timber", load("res://assets/landscape/pilot-station/Wood050_1K-JPG_Color.jpg"))
	var node := MeshInstance3D.new()
	node.name = "PavilionFinishes"
	node.mesh = kit.to_mesh(material)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _band(kit: MeshKit, x: float, z: float, base: float, top: float, tag: Color) -> void:
	var corners := [Vector3(-x, base, z), Vector3(x, base, z), Vector3(x, base, -z), Vector3(-x, base, -z)]
	var rise := Vector3.UP * (top - base)
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		kit.quad(a, b, b + rise, a + rise, tag)


static func _paving(kit: MeshKit, x0: float, x1: float, z0: float, z1: float) -> void:
	var y := 0.154
	kit.quad(Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0), SLAB)
