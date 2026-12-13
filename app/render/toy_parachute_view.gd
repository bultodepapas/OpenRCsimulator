extends RefCounted
## Presentation only. Carrier and independent world nodes receive detached
## render-space samples. No camera, render delta or wall clock drives the pose.
const Art := preload("res://render/toy_parachute_mesh.gd")
const Lamp := preload("res://render/lighting/rgb_lamp.gdshader")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")


# Four sliding leaves per side, in individual tracks below the packed rolls.
const LEAVES := 4
const FIRST_X := 0.00625
const PITCH := 0.0123


class Toy:
	var band: Node3D
	var body: Node3D
	var canopy: MeshInstance3D
	var lines: MeshInstance3D
	var cloth: ShaderMaterial
	var lens: StandardMaterial3D
	var halo: ShaderMaterial
	var markers: Array[MeshInstance3D] = []
	var power := -1.0
	var exposure := -1.0
	var lantern := false
	var glow := -1.0
	var weights := Vector4(-1, -1, -1, -1)

var _pod: Node3D
var _world: Node3D
var _doors: Array[MeshInstance3D] = []
var _opening := 0.0
var _toys: Array[Toy] = []
var _shader: Shader
var _ball: SphereMesh
var _box: BoxMesh
var _quad: QuadMesh
var _ink: StandardMaterial3D
var _ivory: StandardMaterial3D
var _meshes := {}


func setup(carrier: Node3D, world_parent: Node3D, mount_local: Vector3, slots: Array) -> void:
	dispose()
	if slots.is_empty():
		return
	_shader = Shader.new()
	_shader.code = Art.FABRIC
	_ink = _paint(Color("21354c"))
	_ivory = _paint(Color("eff3ed"))
	_ball = SphereMesh.new()
	_ball.height = 1.0
	_ball.radius = 0.5
	_ball.radial_segments = 12
	_ball.rings = 6
	_box = BoxMesh.new()
	_pod = _node(carrier, "ToyPod", mount_local)
	_world = _node(world_parent, "ToyDrops")
	_world.top_level = true
	_world.transform = Transform3D.IDENTITY
	_build_pod()
	for i in slots.size():
		_add_toy(slots[i], i, slots.size())


func dispose() -> void:
	for node in [_pod, _world]:
		if is_instance_valid(node):
			node.free()
	_pod = null
	_world = null
	_doors.clear()
	_opening = 0.0
	_toys.clear()
	_meshes.clear()
	_shader = null
	_ink = null
	_ivory = null
	_ball = null
	_box = null
	_quad = null


static func _paint(color: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.57
	return paint


static func _node(parent: Node3D, label: String, pos := Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	node.name = label
	node.position = pos
	parent.add_child(node)
	return node


static func _part(parent: Node3D, label: String, mesh: Mesh, paint: Material,
		pos := Vector3.ZERO, size := Vector3.ONE) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = label
	piece.mesh = mesh
	piece.material_override = paint
	piece.position = pos
	piece.scale = size
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(piece)
	return piece


func _build_pod() -> void:
	_part(_pod, "Roof", _box, _ink, Vector3(0, 0.031, 0), Vector3(0.105, 0.008, 0.2))
	for side in [-1.0, 1.0]:
		_part(_pod, "Fairing", _ball, _ivory, Vector3(0, 0, side * 0.1), Vector3(0.105, 0.069, 0.015))
		_part(_pod, "Rail", _box, _ivory, Vector3(side * 0.049, 0, 0), Vector3(0.007, 0.062, 0.196))
		_part(_pod, "Rim", _box, _ink, Vector3(side * 0.051, -0.033, 0), Vector3(0.003, 0.004, 0.196))
		var track := _node(_pod, "Left" if side < 0 else "Right")
		if side < 0:
			track.rotation.y = PI
		for i in LEAVES:
			var center := Vector3(FIRST_X + PITCH * i, -0.034625 + i * 0.0009, 0)
			var finish := _ink if i == 0 else _ivory
			_doors.append(_part(track, "Leaf%d" % i, _box, finish, center, Vector3(0.0124, 0.00075, 0.184)))


func _slide(opening: float) -> void:
	if opening == _opening:
		return
	_opening = opening
	# Each half retracts under its own rim. The outer leaf stays fixed.
	for i in LEAVES - 1:
		var x := FIRST_X + PITCH * lerpf(i, LEAVES - 1, opening)
		_doors[i].position.x = x
		_doors[i + LEAVES].position.x = x


func _add_toy(spec: Dictionary, index: int, count: int) -> void:
	var toy := Toy.new()
	_toys.append(toy)
	var primary := _paint(spec.primary)
	var secondary := _paint(spec.secondary)
	var station := (index - (count - 1) * 0.5) * 0.046
	toy.band = _node(_pod, "Pack%d" % index, Vector3(0, -0.002, station))
	_part(toy.band, "Roll", _ball, primary, Vector3.ZERO, Vector3(0.070, 0.055, 0.044))
	_part(toy.band, "Stripe", _ball, secondary, Vector3.ZERO, Vector3(0.035, 0.057, 0.045))
	for side in [-1.0, 1.0]:
		_part(toy.band, "Tab", _box, primary, Vector3(0.053 * side, 0, 0), Vector3(0.002, 0.012, 0.032))

	toy.body = _node(_world, "Toy%d" % index)
	toy.body.hide()
	_part(toy.body, "Suit", _ball, primary, Vector3(0, -0.011, 0), Vector3(0.037, 0.039, 0.03))
	_part(toy.body, "Helmet", _ball, secondary, Vector3(0, 0.015, 0), Vector3(0.042, 0.04, 0.04))
	_part(toy.body, "Visor", _ball, _ink, Vector3(0, 0.014, -0.01), Vector3(0.038, 0.022, 0.024))
	for side in [-1.0, 1.0]:
		_part(toy.body, "Boot", _ball, _ink, Vector3(side * 0.009, -0.029, -0.003), Vector3(0.016, 0.012, 0.022))
	if spec.light != "off":
		toy.lantern = spec.light == "lantern"
		toy.lens = _paint(Color("ffefd6"))
		toy.lens.emission = Color("ffc472") if toy.lantern else Color("c4ffdf")
		if not _quad:
			LightingPolicy.register()
			_quad = QuadMesh.new()
		toy.halo = ShaderMaterial.new()
		toy.halo.shader = Lamp
		toy.halo.set_shader_parameter(&"light_color", toy.lens.emission)
		toy.halo.set_shader_parameter(&"size_m", 0.026)
		toy.halo.set_shader_parameter(&"min_px", 2.5)
		toy.halo.set_shader_parameter(&"display_cap", 0.9)
		for j in (2 if spec.light == "twin" else 1):
			var socket := Vector3(0.021 if j == 0 else -0.021, 0.002, 0)
			if toy.lantern:
				socket = Vector3(0, 0.035, 0)
			_part(toy.body, "Socket", _ball, _ink, socket, Vector3(0.014, 0.009, 0.014))
			var center := socket + Vector3.UP * 0.004
			_part(toy.body, "Lens", _ball, toy.lens, center, Vector3.ONE * 0.011)
			toy.markers.append(_part(toy.body, "Halo", _quad, toy.halo, center))

	var diameter: float = spec.diameter
	if not _meshes.has(diameter):
		_meshes[diameter] = [Art.build(diameter, false), Art.build(diameter, true)]
	toy.cloth = ShaderMaterial.new()
	toy.cloth.shader = _shader
	toy.cloth.set_shader_parameter(&"primary", spec.primary)
	toy.cloth.set_shader_parameter(&"secondary", spec.secondary)
	toy.canopy = _part(toy.body, "Canopy", _meshes[diameter][0], toy.cloth)
	toy.lines = _part(toy.body, "Lines", _meshes[diameter][1], _ivory)
	toy.lines.visibility_range_end = 36.0 * diameter
	toy.lines.visibility_range_end_margin = 2.0 * diameter


func present(frame: Dictionary, night: float, _reduced_flashes: bool, detail: int = 0, exposure: float = 1.0) -> void:
	if not is_instance_valid(_pod) or not is_instance_valid(_world):
		return
	_slide(clampf(frame.door, 0.0, 1.0))
	for i in _toys.size():
		var toy := _toys[i]
		var sample: Dictionary = frame.slots[i]
		toy.band.visible = sample.phase == "stowed"
		toy.body.visible = not toy.band.visible and sample.phase != "retired"
		if not toy.body.visible:
			continue
		var fill := clampf(sample.fill, 0.0, 1.0)
		var settle := clampf(sample.collapse, 0.0, 1.0)
		var stretch := smoothstep(0.02, 0.15, sample.age)
		var spread := sqrt(fill)
		var flown := 1.0 - settle
		# Fill represents area. Stretch the lines before blooming to sqrt(area).
		var weights := Vector4(flown * (1.0 - spread) * stretch, flown * spread,
				settle * (1.0 - spread), settle * spread)
		if weights != toy.weights:
			for j in 4:
				toy.canopy.set_blend_shape_value(j, weights[j])
				toy.lines.set_blend_shape_value(j, weights[j])
			toy.weights = weights
		var lean := _lean(sample.flow, sample.age, i, fill, settle)
		var pose := Transform3D(lean, sample.position)
		if toy.body.transform != pose:
			toy.body.transform = pose
		if toy.lens:
			_light(toy, clampf(night, 0.0, 1.0), detail, fill * flown, exposure)


static func _lean(flow: Vector3, age: float, slot: int, fill: float, settle: float) -> Basis:
	var speed := flow.length()
	var lateral := Vector3(flow.x, 0, flow.z)
	# The narrow streamer follows the slipstream much closer to horizontal.
	var trail := lateral / maxf(1.0, absf(flow.y) + 0.06 * speed)
	var turn := trail.lerp(lateral * (0.75 / maxf(0.5, speed)), sqrt(fill))
	var swing := Vector3(sin(age * 3.5 + slot), 0, cos(age * 4.1 + 2 * slot))
	var tilt := turn + swing * (0.09 * fill * minf(speed, 1.0))
	# Straighten the figure first. The folded skirt's local +X then lies
	# downwind, using the last airborne flow held by the contact sample.
	var axis := (Vector3.UP + tilt * (1.0 - smoothstep(0.0, 0.5, settle))).normalized()
	var lean := Basis(Quaternion(Vector3.UP, axis))
	if settle > 0.0 and lateral.length_squared() > 0.0001:
		var yaw := atan2(-flow.z, flow.x) * smoothstep(0.0, 1.0, settle)
		lean *= Basis(Vector3.UP, yaw)
	return lean


# The steady lens also serves reduced-flash users. A lantern affects only its
# own cloth, never the carrier, terrain, or the shared scene light budget.
static func _light(toy: Toy, night: float, detail: int, open: float, exposure: float) -> void:
	var capped := night / maxf(1.0, exposure)
	var energy := (0.6 if detail == 1 else 0.9) * capped
	var power := night if detail != 1 else 0.0
	if toy.power != power:
		for marker in toy.markers:
			marker.visible = power > 0.0
		toy.halo.set_shader_parameter(&"effect_gain", power)
		toy.power = power
	if power > 0.0 and toy.exposure != exposure:
		toy.halo.set_shader_parameter(&"local_exposure", exposure)
		toy.exposure = exposure
	if toy.lens.emission_enabled != (energy > 0.0):
		toy.lens.emission_enabled = energy > 0.0
	if not is_equal_approx(toy.lens.emission_energy_multiplier, energy):
		toy.lens.emission_energy_multiplier = energy
	if toy.lantern:
		var glow := open * capped if detail == 0 or detail >= 3 else 0.0
		if glow != toy.glow:
			toy.cloth.set_shader_parameter(&"lantern", glow)
			toy.glow = glow
