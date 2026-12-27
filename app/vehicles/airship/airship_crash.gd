## Disposable blimp presentation. A hull hit can load the envelope through the
## gondola or a fin. The local crease is estimated and implies no gas leak.
extends RefCounted

const Effects := preload("res://render/crash/effects.gd")
const Director := preload("res://render/crash/director.gd")
const Frames := preload("res://render/frames.gd")
const Presentation := preload("res://vehicles/airship/airship_presentation.gd")
const DURATION := 4.0

# Retain only the authored surface descriptors. Mesh data and deformations
# always belong to the current visual.
static var _envelope_targets := {}

var age := 0.0
var strength := 0.0
var continuous := PackedFloat64Array()
var fabric: MeshInstance3D
var ground_fx: Effects
var _shell: MeshInstance3D
var _original: Material
var _slot := -1
var _model: Node3D
var _rest := Transform3D.IDENTITY
var _motors := PackedFloat64Array()
var _recoil := Vector3.ZERO
var _coast := 0.0


func start(visual: RefCounted, reason: String, crash: Dictionary, contact: Dictionary,
		controls := PackedFloat64Array(), ground_hit := {}) -> void:
	reset()
	var state: PackedFloat64Array = crash.get("state", PackedFloat64Array())
	if state.size() != 13 or visual == null or not is_instance_valid(visual.model):
		return
	_model = visual.model
	_rest = _model.transform
	continuous = controls.duplicate()
	_motors = continuous.slice(0, 4)
	_coast = 0.12 if reason == "Propeller strike" else 0.65
	var down := Frames.quat_to_render(state.slice(6, 10)).transposed() * Vector3.DOWN
	var velocity := Frames.ned_to_render([state[3], state[4], state[5]])
	var direction := down
	var speed := maxf(0.0, velocity.dot(down))
	var hull := reason.begins_with("Hard envelope impact") and bool(contact.get("hull_contact", false))
	if hull:
		speed = float(contact.get("hull_approach_mps", 0.0))
	elif reason.begins_with("Obstacle strike"):
		# No obstacle witness or normal in this receipt. Show the arrest of
		# translation, without guessing which part tore or marking the ground.
		speed = velocity.length()
		direction = velocity.normalized()
	strength = clampf(speed / 6.0, 0.0, 1.0)
	_recoil = -direction * _model.scale.x * strength * 0.11
	if hull and strength > 0.0:
		if not ground_hit.is_empty(): down = ground_hit.down
		_build_fabric(visual, down, ground_hit.get("probe", Vector3.INF))
	_update()


## The receipt identifies a hull strike but omits the individual probe.
## Project the accepted pose once and use the deepest buried witness as a
## visual estimate. A missing or clear witness must leave the ground clean.
static func ground_contact(state: PackedFloat64Array, points: PackedFloat64Array, sample: Callable) -> Dictionary:
	var rotation := Frames.quat_to_render(state.slice(6, 10))
	var origin := Frames.ned_to_render(state.slice(0, 3))
	var deepest := 0.0
	var hit := {}
	for i in range(0, points.size(), 3):
		var probe := Frames.ned_to_render(points.slice(i, i + 3))
		var pos := origin + rotation * probe
		var terrain: PackedFloat64Array = sample.call(-pos.z, pos.x)
		if terrain.size() != 3 or terrain[0] - pos.y <= deepest: continue
		deepest = terrain[0] - pos.y
		var up := Vector3(-terrain[2], 1.0, terrain[1]).normalized()
		pos.y = terrain[0]
		hit = {point = pos, up = up, probe = probe, down = rotation.transposed() * -up,
			velocity = rotation * Frames.ned_to_render(state.slice(3, 6))}
	return hit


func show_ground(parent: Node3D, hit: Dictionary, field: Dictionary, replaying: bool) -> void:
	if hit.is_empty() or strength <= 0.0: return
	ground_fx = Effects.new()
	parent.add_child(ground_fx)
	var pos: Vector3 = hit.point
	ground_fx.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, hit.up)), pos)
	ground_fx.prepare_touch()
	var motion := ground_fx.global_basis.transposed() * (hit.velocity as Vector3)
	var surface := Director.surface_at(field, -pos.z, pos.x)
	if replaying:
		ground_fx.mark(Vector3.ZERO, motion, 0.06 + 0.11 * strength, false, surface)
	else:
		ground_fx.touch(Vector3.ZERO, motion, 0.5 * strength, surface)


func advance(delta: float, held: bool) -> float:
	if is_instance_valid(ground_fx) and age < DURATION:
		ground_fx.update(delta, held)
	if held or age >= DURATION or delta <= 0.0:
		return 0.0
	var before := age
	age = minf(age + delta, DURATION)
	_update()
	return minf(age, _coast) - minf(before, _coast)


func _update() -> void:
	# The session is terminal and its motor state remains frozen. Only the
	# disposable visual copy coasts to a stop.
	var drive := 1.0 - smoothstep(0.0, _coast, age)
	for i in _motors.size():
		continuous[i] = _motors[i] * drive
	var pulse := exp(-4.2 * age) * sin(9.5 * age)
	if is_instance_valid(_model):
		_model.position = _rest.origin + _recoil * pulse
	if is_instance_valid(fabric):
		# Fast compression, partial elastic recovery, then a residual crease
		# on hard impacts. The displacement does not represent gas loss.
		var set_in := smoothstep(0.35, 0.95, strength) * smoothstep(0.25, DURATION, age)
		fabric.set_blend_shape_value(0, strength * (0.17 + 0.80 * exp(-3.0 * age) + 0.62 * set_in))


func reset() -> void:
	if is_instance_valid(ground_fx): ground_fx.free()
	ground_fx = null
	if is_instance_valid(_model):
		_model.transform = _rest
	if is_instance_valid(_shell) and _slot >= 0:
		_shell.set_surface_override_material(_slot, _original)
	if is_instance_valid(fabric):
		fabric.free()
	fabric = null
	_model = null
	_shell = null
	_slot = -1
	_original = null
	age = 0.0
	strength = 0.0
	continuous.clear()
	_motors.clear()


## Reuse the paint slot and its active material. Move only the flexible
## envelope, leaving gondola, fins and shafts on their original surfaces.
func _build_fabric(visual: RefCounted, down: Vector3, probe: Vector3) -> void:
	var target := _envelope_target(visual.active_skin)
	if target.is_empty():
		return
	var shell := visual.root.get_node_or_null(target.node_path) as MeshInstance3D
	var slot := int(target.surface)
	if shell == null or shell.mesh == null or slot >= shell.mesh.get_surface_count():
		return
	var source := shell.mesh.surface_get_material(slot)
	if source == null or source.resource_name != target.material:
		return
	var arrays := shell.mesh.surface_get_arrays(slot)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var support := -INF
	for p in vertices:
		support = maxf(support, p.dot(down))
	var moved := vertices.duplicate()
	var bent := normals.duplicate()
	for i in vertices.size():
		var p := vertices[i]
		var depth := 0.25 - (support - p.dot(down))
		if depth <= 0.0:
			continue
		var weight := smoothstep(0.0, 0.25, depth)
		if probe.is_finite():
			var offset := (p - probe / _model.scale.x).slide(down)
			weight *= 1.0 - smoothstep(0.08, 0.85, offset.length())
		var fold := sin(26.0 * p.z + 11.0 * p.x) * 0.014
		moved[i] -= down * weight * (0.155 + fold)
		bent[i] = normals[i].lerp(down, weight * 0.75).normalized()
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = moved
	shape[Mesh.ARRAY_NORMAL] = bent
	shape[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
	var patch := ArrayMesh.new()
	patch.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	patch.add_blend_shape("compression")
	patch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [shape])
	patch.surface_set_material(0, shell.get_active_material(slot))
	fabric = MeshInstance3D.new()
	fabric.name = "CompressedEnvelope"
	fabric.mesh = patch
	fabric.layers = shell.layers
	shell.add_child(fabric)
	_shell = shell
	_slot = slot
	_original = shell.get_surface_override_material(slot)
	var hidden := StandardMaterial3D.new()
	hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hidden.albedo_color.a = 0.0
	shell.set_surface_override_material(slot, hidden)


static func _envelope_target(skin_id: String) -> Dictionary:
	if _envelope_targets.is_empty():
		var document: Variant = JSON.parse_string(FileAccess.get_file_as_string(Presentation.SOURCE_PATH))
		if document is Dictionary:
			for skin: Dictionary in document.skins:
				for slot: Dictionary in skin.paint_slots:
					if slot.id == "envelope" and not slot.targets.is_empty():
						_envelope_targets[skin.id] = slot.targets[0]
						break
	return _envelope_targets.get(skin_id, {})
