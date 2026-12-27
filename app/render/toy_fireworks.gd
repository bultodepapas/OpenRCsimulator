## Detachable display toys. Analytic animation on the flight clock, with no vehicle or damage inputs.
extends RefCounted

const Choice := preload("res://app_state/firework_choice.gd")
const Models := preload("res://assets/toy_fireworks/show.glb")
const Magnifier := preload("res://render/camera/magnifier.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const Spark := preload("res://render/lighting/rgb_lamp.gdshader")
const KeyLabels := preload("res://ui/key_labels.gd")
const MAX_RAYS := 64
const BURST_S := 1.1
const COLORS := [Color("ffb43d"), Color("ff4578"), Color("52eaff"), Color("fff4ca")]

var _toys: Array[MeshInstance3D] = []
var _active: Array[Display] = []


## Home supplies a single preview carrier. In flight each shoe rides its folding panel.
static func mount(id: String, choice: String, left: Node3D, right: Node3D) -> Array[MeshInstance3D]:
	var toys: Array[MeshInstance3D] = []
	if not Choice.valid(id, choice) or left == null or right == null:
		return toys
	var models := Models.instantiate()
	var seats: Array = Choice.SEATS[id]
	for i in seats.size():
		var kind := "Bomb" if i == 0 else "Rocket"
		if choice != "both" and choice != kind.to_lower() + "s":
			continue
		for side in [-1, 1]:
			var shoe := MeshInstance3D.new()
			shoe.name = kind + "Shoe"
			shoe.mesh = models.get_node(kind + "Shoe").mesh
			shoe.position = seats[i] * Vector3(side, 1, 1) + Vector3.DOWN * (0.069 if i == 0 else 0.050)
			var toy := MeshInstance3D.new()
			toy.name = kind
			toy.mesh = models.get_node(kind).mesh
			shoe.add_child(toy)
			(left if side < 0 else right).add_child(shoe)
			Magnifier.tag(shoe)
			toys.append(toy)
	models.free()
	return toys


func setup(id: String, choice: String, model: Node3D) -> bool:
	_toys = mount(id, choice, model.find_child("wing_left_fixed", true, false),
		model.find_child("wing_right_fixed", true, false))
	return not _toys.is_empty()


func reset() -> void:
	for show in _active:
		show.free()
	_active.clear()
	for toy in _toys:
		toy.show()


func release(world: Node3D, rocket: bool, clock_s: float, velocity: Vector3) -> void:
	for toy in _toys:
		if toy.visible and (toy.name == &"Rocket") == rocket:
			var show := Display.new()
			world.add_child(show)
			show.start(toy, rocket, clock_s, velocity)
			toy.hide()
			_active.append(show)
			return


func remaining() -> String:
	var bombs := 0
	var rockets := 0
	for toy in _toys:
		if toy.visible:
			if toy.name == &"Rocket":
				rockets += 1
			else:
				bombs += 1
	return "%s × %d    %s × %d" % [KeyLabels.label(KEY_X), bombs, KeyLabels.label(KEY_M), rockets]


func present(clock_s: float, ground: Callable, camera: Basis, exposure: float) -> void:
	for i in range(_active.size() - 1, -1, -1):
		var show := _active[i]
		if show.finished(clock_s, ground, camera, exposure):
			_active.remove_at(i)
			show.free()


## At most one display per carried toy. A short warm trail becomes a coloured starburst.
class Display extends Node3D:
	var body := MeshInstance3D.new()
	var glitter: MultiMeshInstance3D
	var velocity: Vector3
	var launch_s: float
	var burst_s: float
	var rocket: bool
	var centre: Vector3

	func start(toy: MeshInstance3D, powered: bool, clock_s: float, inherited: Vector3) -> void:
		name = "Firework"
		global_position = toy.global_position
		rocket = powered
		launch_s = clock_s
		burst_s = 0.95 if rocket else 2.4
		body.mesh = toy.mesh
		body.basis = toy.global_basis
		add_child(body)
		velocity = inherited - body.basis.y * 1.5
		if rocket:
			velocity -= body.basis.z * 19.0

	func path(t: float) -> Vector3:
		return velocity * t + Vector3.DOWN * (4.905 * t * t)

	func finished(clock_s: float, ground: Callable, camera: Basis, exposure: float) -> bool:
		var age := clock_s - launch_s
		if age < 0.0 or age >= burst_s + BURST_S:
			return true
		if body.visible:
			body.position = path(minf(age, burst_s))
			var point := body.global_position
			var floor_y: float = ground.call(point.x, point.z)
			if is_finite(floor_y) and point.y <= floor_y + 0.20:
				burst_s = minf(age, burst_s)
				body.global_position.y = floor_y + 0.20
			if age >= burst_s:
				body.hide()
				centre = body.position
			else:
				var direction := velocity + Vector3.DOWN * (9.81 * age)
				if direction.length_squared() > 0.001 and direction.cross(Vector3.UP).length_squared() > 0.001:
					body.basis = Basis.looking_at(direction, Vector3.UP)
		if not Policy.effects_allowed():
			if glitter != null:
				glitter.hide()
			return not body.visible
		if glitter == null:
			_make_sparks()
		glitter.show()
		glitter.material_override.set_shader_parameter("local_exposure", exposure)
		if body.visible:
			_trail(age, camera)
		else:
			_burst(age - burst_s, camera)
		return false

	func _make_sparks() -> void:
		var material := ShaderMaterial.new()
		material.shader = Spark
		material.set_shader_parameter("vfx_mode", 1.0)
		var pool := MultiMesh.new()
		pool.transform_format = MultiMesh.TRANSFORM_3D
		pool.use_colors = true
		pool.mesh = QuadMesh.new()
		pool.instance_count = MAX_RAYS * 2
		glitter = MultiMeshInstance3D.new()
		glitter.multimesh = pool
		glitter.material_override = material
		glitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(glitter)
		Magnifier.tag(glitter)

	func _trail(age: float, camera: Basis) -> void:
		var count := mini(24, ceili(age * 90.0))
		glitter.multimesh.visible_instance_count = count
		for i in count:
			var fade := 1.0 - i / 24.0
			var point := path(age - i / 90.0)
			var size := fade * (0.34 if rocket else 0.23)
			glitter.multimesh.set_instance_transform(i, Transform3D(camera.scaled(Vector3.ONE * size), point))
			glitter.multimesh.set_instance_color(i, Color(COLORS[0 if rocket else 1], fade))

	func _burst(t: float, camera: Basis) -> void:
		var count := int(MAX_RAYS * Policy.effect_density())
		glitter.multimesh.visible_instance_count = count * 2
		var fade := smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.22, BURST_S, t))
		var radius := 3.6 * (1.0 - exp(-2.8 * t))
		var base := centre + Vector3.DOWN * (1.6 * t * t)
		var sprite := camera.scaled(Vector3.ONE * (0.30 + 0.16 * fade))
		for i in count:
			var y := 1.0 - 2.0 * (i + 0.5) / count
			var angle := i * 2.399963 # golden angle
			var r := sqrt(1.0 - y * y)
			var ray := Vector3(r * cos(angle), y, r * sin(angle))
			var point := base + ray * radius
			var color: Color = COLORS[i % COLORS.size()]
			glitter.multimesh.set_instance_transform(i, Transform3D(sprite, point))
			glitter.multimesh.set_instance_color(i, Color(color, fade))
			# A tapered-looking tail along the projected path, foreshortened for rays towards the eye.
			var tail := ray * (radius * 0.34) + Vector3.DOWN * (0.6 * t * t)
			var along := tail.slide(camera.z)
			var across := camera.z.cross(along).normalized() * 0.16
			var streak := Basis(along * 1.8, across, camera.z)
			glitter.multimesh.set_instance_transform(count + i, Transform3D(streak, point - tail * 0.43))
			glitter.multimesh.set_instance_color(count + i, Color(color, fade * 0.74))
