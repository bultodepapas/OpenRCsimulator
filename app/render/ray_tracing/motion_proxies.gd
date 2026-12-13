## VQ-RT-S9: rigid stand-ins for the field's wind-driven cloth, so the windsock's sock and the flags cast ray-traced
## shadows in the engine-owned caster scene (docs/research/ray-tracing/VQ-RT-S9/README.md). Their shaders deform the
## cloth (windsock_fabric.gdshader, flag.gdshader), so the meshes the engine would build from cannot be traced; the
## windsock's drawn centreline (`centreline` meta on its Fabric, windsock.gd `_apply_motion`) and a flag's cloth grid
## (`cloth_points` of its ShaderMaterial, flag.gd `publish`) are on the CPU, and a few rigid shadow-only pieces follow
## them by transform, which the engine traces every frame without a rebuild.
##
## The pieces live under one holder node owned by the controller, never under the cues themselves (the projected
## field cues and the casters' collection walk those). Created only for the Full mode's whole-field engine scene;
## the script registry never sees them. Rendering only: no simulation access.
extends RefCounted

## Tapered segments along the windsock's centreline, and the sides of each.
const WINDSOCK_SEGMENTS := 6
const CYLINDER_SIDES := 8
## A limp sock keeps this share of its inflated radius (it hangs as a narrow tube, not a line).
const LIMP_RADIUS_SHARE := 0.35
## A flag's grid (flag_motion.gd): 9 columns from the hoist (u = 0) to the fly, 5 rows from the top; row-major.
const FLAG_COLUMNS := 9
const FLAG_ROWS := 5
## Pieces per flag: column strips × row bands, each the best-fit parallelogram of its patch of the grid.
const FLAG_STRIP_COLUMNS: Array[int] = [0, 2, 4, 6, 8]
const FLAG_BAND_ROWS: Array[int] = [0, 2, 4]
const FLAG_THICKNESS_M := 0.01
const WINDSOCK_META := &"windsock_motion"
## On every piece: it is a proxy (engine_scene.gd shows it only while marked), whether its cloth is drawn now
## (`SHOWN_META`), and whether the engine scene marks it now (`MARKED_META`). A piece is visible only while both hold:
## an unmarked piece must never reach the sun's shadow maps (under the Native technique the cloth casts there itself).
const PROXY_META := &"openrc_rt_motion_proxy"
const SHOWN_META := &"openrc_rt_proxy_shown"
const MARKED_META := &"openrc_rt_proxy_marked"
const HOLDER_NAME := "RayTracedMotionProxies"

var holder: Node3D = null
## [{root: WeakRef (the windsock's Node3D), fabric: WeakRef, pieces: Array[MeshInstance3D], centreline, inflation}]
var windsocks: Array[Dictionary] = []
## [{node: WeakRef (the flag's MeshInstance3D), material: WeakRef, pieces: Array[MeshInstance3D], points}]
var flags: Array[Dictionary] = []
var updated_frames := 0

const PLAN_CLOTH := &"openrc_rt_plan_cloth"
var audit := Callable()
## E2b developer trial. Only flag patch transforms may come from this provider.
var native_flag := Callable()
var _flag_batches := 0
var _flag_fallbacks := 0
var _comparisons := 0
var _errors := 0
var _checked_pieces := 0

static var _cylinder: ArrayMesh = null
static var _box: ArrayMesh = null


## Whether `node` is the root of a windsock built by windsock.gd.
static func is_windsock(node: Node) -> bool:
	return node != null and node.has_meta(WINDSOCK_META)


## Whether `node` is a flag built by flag.gd (a MeshInstance3D whose ShaderMaterial carries the cloth grid).
static func is_flag(node: Node) -> bool:
	return node is MeshInstance3D and node.has_method(&"advance_wind") and _flag_material(node) != null


## Whether `node` moves with a windsock's motion by its node transform (the basket turns with the wind).
static func moves_with_wind(node: Node) -> bool:
	var walk := node
	while walk != null:
		if is_windsock(walk):
			return true
		walk = walk.get_parent()
	return false


static func _flag_material(node: Node) -> ShaderMaterial:
	var mesh := node as MeshInstance3D
	if mesh == null:
		return null
	var material := mesh.material_override as ShaderMaterial
	if material == null:
		material = mesh.get("_material") as ShaderMaterial
	if material == null or not material.get_shader_parameter(&"cloth_points") is PackedVector3Array:
		return null
	return material


## Builds the pieces for every windsock and flag among the field's wind cues (`wind_cues` meta, render/field.gd) under
## a holder added to `owner`. `windsock_filter`: only the windsocks it contains get pieces (the controller passes the
## ones whose cue it traces); null takes them all. Returns the number of pieces.
func build(field: Node3D, owner: Node, windsock_filter: Variant = null) -> int:
	free_all()
	if field == null or owner == null or not owner.is_inside_tree():
		return 0
	holder = Node3D.new()
	holder.name = HOLDER_NAME
	holder.top_level = true
	owner.add_child(holder)
	var count := 0
	for cue: Variant in field.get_meta("wind_cues", []):
		if not is_instance_valid(cue):
			continue
		if is_windsock(cue):
			if windsock_filter is Array and not (windsock_filter as Array).has(cue):
				continue
			var fabric := (cue as Node).get_node_or_null(^"Fabric") as MeshInstance3D
			if fabric == null:
				continue
			var pieces := _pieces(WINDSOCK_SEGMENTS, _cylinder_mesh(), _colour_material(fabric, Color(0.85, 0.42, 0.16)))
			windsocks.append({"root": weakref(cue), "fabric": weakref(fabric), "pieces": pieces,
				"centreline": PackedVector3Array(), "inflation": -1.0})
			count += pieces.size()
		elif is_flag(cue):
			var strips := (FLAG_STRIP_COLUMNS.size() - 1) * (FLAG_BAND_ROWS.size() - 1)
			var pieces := _pieces(strips, _box_mesh(), _colour_material(cue as MeshInstance3D, Color(0.6, 0.6, 0.65)))
			flags.append({"node": weakref(cue), "material": weakref(_flag_material(cue)), "pieces": pieces,
				"points": PackedVector3Array()})
			count += pieces.size()
	update(true)
	return count


## Every piece, for marking.
func nodes() -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for record: Dictionary in windsocks + flags:
		result.append_array(record.pieces)
	return result


## The pieces standing in for the windsock rooted at `root` (empty when it has none).
func windsock_pieces(root: Node) -> Array[MeshInstance3D]:
	for record: Dictionary in windsocks:
		if (record.root as WeakRef).get_ref() == root:
			return record.pieces
	return []


## Once per frame, before the engine builds its TLAS: moves the pieces to the cloth's current shape. A cue whose
## published state did not change costs one comparison. Returns true when any piece moved.
func update(force := false) -> bool:
	var moved := false
	for record: Dictionary in windsocks:
		moved = _update_windsock(record, force) or moved
	for record: Dictionary in flags:
		moved = _update_flag(record, force) or moved
	if moved:
		updated_frames += 1
	return moved


func free_all() -> void:
	if is_instance_valid(holder):
		if holder.get_parent() != null:
			holder.get_parent().remove_child(holder)
		holder.queue_free()
	holder = null
	windsocks.clear()
	flags.clear()


func describe() -> Dictionary:
	var result := {"windsocks": windsocks.size(), "flags": flags.size(), "segments": nodes().size(),
		"updated_frames": updated_frames}
	if native_flag.is_valid():
		result.flag_provider = {"batches": _flag_batches, "fallbacks": _flag_fallbacks}
	if audit.is_valid():
		result.cloth_audit = {"comparisons": _comparisons, "errors": _errors, "pieces": _checked_pieces}
	return result


## Only detached values reach the predictor. Keep the current frame's script
## transforms even when the observer has no answer.
func _compare(world: Transform3D, points: PackedVector3Array, flag: bool, radii: Vector2, pieces: Array[MeshInstance3D]) -> void:
	_comparisons += 1
	var transforms: Variant = audit.call(PLAN_CLOTH, [world, points, flag, radii])
	if not transforms is Array or transforms.size() != pieces.size():
		_errors += 1
		return
	for i in pieces.size():
		_checked_pieces += 1
		if not transforms[i] is Transform3D or not pieces[i].global_transform.is_equal_approx(transforms[i]):
			_errors += 1


func _pieces(count: int, mesh: ArrayMesh, material: Material) -> Array[MeshInstance3D]:
	var pieces: Array[MeshInstance3D] = []
	for index in count:
		var piece := MeshInstance3D.new()
		piece.name = "Proxy%d" % holder.get_child_count()
		piece.mesh = mesh
		piece.material_override = material
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		piece.visible = false
		piece.set_meta(PROXY_META, true)
		piece.set_meta(SHOWN_META, false)
		piece.set_meta(MARKED_META, false)
		holder.add_child(piece)
		pieces.append(piece)
	return pieces


## Records whether the piece's cloth is drawn; the piece shows only while the engine scene also marks it.
static func _show(piece: MeshInstance3D, shown: bool) -> void:
	piece.set_meta(SHOWN_META, shown)
	piece.visible = shown and bool(piece.get_meta(MARKED_META, false))


## Called by the engine scene when it marks (`marked` true) or unmarks a piece.
static func set_marked(piece: Node, marked: bool) -> void:
	if piece == null or not piece.has_meta(PROXY_META):
		return
	piece.set_meta(MARKED_META, marked)
	(piece as Node3D).visible = marked and bool(piece.get_meta(SHOWN_META, false))


## A plain material in the cloth's dominant colour, so a traced reflection that hits a piece shows it (patch 0010).
static func _colour_material(source: GeometryInstance3D, fallback: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = fallback
	var colours := load("res://render/ray_tracing/caster_color.gd")
	if colours != null and source != null:
		var resolved: Dictionary = colours.resolve(source)
		if not bool(resolved.get("fallback", true)) and resolved.get("color") is Color:
			material.albedo_color = resolved.color
	return material


func _update_windsock(record: Dictionary, force: bool) -> bool:
	var root := (record.root as WeakRef).get_ref() as Node3D
	var fabric := (record.fabric as WeakRef).get_ref() as MeshInstance3D
	var pieces: Array[MeshInstance3D] = record.pieces
	if root == null or fabric == null or not root.is_inside_tree():
		for piece: MeshInstance3D in pieces:
			_show(piece, false)
		return false
	var shown := fabric.is_visible_in_tree()
	var chain: Variant = fabric.get_meta("centreline", PackedVector3Array())
	var motion: Variant = root.get_meta(WINDSOCK_META)
	var inflation := clampf(float(motion.get("inflation")), 0.0, 1.0) if motion != null else 1.0
	var to_world := root.global_transform
	var dimensions: Dictionary = root.get_meta("windsock_dimensions", {})
	var throat := float(dimensions.get("throat_diameter_m", 0.4)) * 0.5
	var tail := float(dimensions.get("tail_diameter_m", 0.2)) * 0.5
	if not force and record.has("world") and to_world == record.world and throat == record.get("throat") and tail == record.get("tail") \
			and chain == record.centreline and inflation == float(record.inflation) \
			and shown == bool(record.get("shown", false)):
		return false
	record.world = to_world
	record.throat = throat
	record.tail = tail
	record.centreline = chain
	record.inflation = inflation
	record.shown = shown
	var valid := chain is PackedVector3Array and (chain as PackedVector3Array).size() >= 2
	for piece: MeshInstance3D in pieces:
		_show(piece, shown and valid)
	if not valid:
		return true
	var points: PackedVector3Array = chain
	var radius_share := lerpf(LIMP_RADIUS_SHARE, 1.0, inflation)
	var total := 0.0
	for index in range(1, points.size()):
		total += points[index].distance_to(points[index - 1])
	for segment in pieces.size():
		var start := _along(points, total * float(segment) / float(pieces.size()))
		var end := _along(points, total * float(segment + 1) / float(pieces.size()))
		var taper := (float(segment) + 0.5) / float(pieces.size())
		var radius := lerpf(throat, tail, taper) * radius_share
		pieces[segment].global_transform = to_world * _segment_transform(start, end, radius)
	if audit.is_valid():
		_compare(to_world, points, false, Vector2(throat * radius_share, tail * radius_share), pieces)
	return true


func _update_flag(record: Dictionary, force: bool) -> bool:
	var node := (record.node as WeakRef).get_ref() as MeshInstance3D
	var material := (record.material as WeakRef).get_ref() as ShaderMaterial
	var pieces: Array[MeshInstance3D] = record.pieces
	if node == null or material == null or not node.is_inside_tree():
		for piece: MeshInstance3D in pieces:
			_show(piece, false)
		return false
	var shown := node.is_visible_in_tree()
	var grid: Variant = material.get_shader_parameter(&"cloth_points")
	var to_world := node.global_transform
	if not force and record.has("world") and to_world == record.world and grid == record.points and shown == bool(record.get("shown", false)):
		return false
	record.world = to_world
	record.points = grid
	record.shown = shown
	var valid := grid is PackedVector3Array and (grid as PackedVector3Array).size() >= FLAG_COLUMNS * FLAG_ROWS
	for piece: MeshInstance3D in pieces:
		_show(piece, shown and valid)
	if not valid:
		return true
	var points: PackedVector3Array = grid
	if native_flag.is_valid() and not audit.is_valid():
		if _apply_flag_batch(native_flag.call(PLAN_CLOTH, [to_world, points, true, Vector2.ZERO]), pieces):
			_flag_batches += 1
			return true
		_flag_fallbacks += 1
	var index := 0
	for band in FLAG_BAND_ROWS.size() - 1:
		var top := FLAG_BAND_ROWS[band]
		var bottom := FLAG_BAND_ROWS[band + 1]
		for strip in FLAG_STRIP_COLUMNS.size() - 1:
			var left := FLAG_STRIP_COLUMNS[strip]
			var right := FLAG_STRIP_COLUMNS[strip + 1]
			pieces[index].global_transform = to_world * _patch_transform(points[top * FLAG_COLUMNS + left],
				points[top * FLAG_COLUMNS + right], points[bottom * FLAG_COLUMNS + left],
				points[bottom * FLAG_COLUMNS + right])
			index += 1
	if audit.is_valid():
		_compare(to_world, points, true, Vector2.ZERO, pieces)
	return true


## The point `distance` metres along the polyline `points` (of total length beyond its end: the last point).
## Validate the entire batch before the first scene write. On failure the caller
## evaluates the current grid in script, so no piece is left one frame behind.
static func _apply_flag_batch(transforms: Variant, pieces: Array[MeshInstance3D]) -> bool:
	if not transforms is Array or transforms.size() != pieces.size():
		return false
	for pose: Variant in transforms:
		if not pose is Transform3D or not pose.is_finite():
			return false
	for index in pieces.size():
		pieces[index].global_transform = transforms[index]
	return true


static func _along(points: PackedVector3Array, distance: float) -> Vector3:
	var walked := 0.0
	for index in range(1, points.size()):
		var length := points[index].distance_to(points[index - 1])
		if walked + length >= distance and length > 0.0:
			return points[index - 1].lerp(points[index], (distance - walked) / length)
		walked += length
	return points[points.size() - 1]


## The unit cylinder (radius 1, from y = 0 to y = 1) mapped onto the segment from `start` to `end` with `radius`.
static func _segment_transform(start: Vector3, end: Vector3, radius: float) -> Transform3D:
	var axis := end - start
	if axis.length_squared() < 1.0e-10:
		axis = Vector3(0.0, 1.0e-4, 0.0)
	var direction := axis.normalized()
	var helper := Vector3.UP if absf(direction.y) < 0.95 else Vector3.RIGHT
	var side := helper.cross(direction).normalized()
	var other := direction.cross(side).normalized()
	return Transform3D(Basis(side * radius, axis, other * radius), start)


## The unit box (centred, size 1) mapped onto the best-fit parallelogram of the four corners of a grid patch, with
## the flag's thickness across it.
static func _patch_transform(top_left: Vector3, top_right: Vector3, bottom_left: Vector3, bottom_right: Vector3) -> Transform3D:
	var across := ((top_right - top_left) + (bottom_right - bottom_left)) * 0.5
	var down := ((bottom_left - top_left) + (bottom_right - top_right)) * 0.5
	var centre := (top_left + top_right + bottom_left + bottom_right) * 0.25
	var normal := across.cross(down)
	normal = normal.normalized() * FLAG_THICKNESS_M if normal.length_squared() > 1.0e-12 else Vector3(0, 0, FLAG_THICKNESS_M)
	if across.length_squared() < 1.0e-10:
		across = Vector3(1.0e-4, 0.0, 0.0)
	if down.length_squared() < 1.0e-10:
		down = Vector3(0.0, -1.0e-4, 0.0)
	return Transform3D(Basis(across, down, normal), centre)


static func _cylinder_mesh() -> ArrayMesh:
	if _cylinder != null:
		return _cylinder
	var vertices := PackedVector3Array()
	for side in CYLINDER_SIDES:
		var a := TAU * float(side) / float(CYLINDER_SIDES)
		var b := TAU * float(side + 1) / float(CYLINDER_SIDES)
		var p0 := Vector3(cos(a), 0.0, sin(a))
		var p1 := Vector3(cos(b), 0.0, sin(b))
		var q0 := p0 + Vector3.UP
		var q1 := p1 + Vector3.UP
		vertices.append_array([p0, q0, p1, p1, q0, q1]) # side quad
		vertices.append_array([Vector3.ZERO, p0, p1]) # bottom cap (the throat end)
		vertices.append_array([Vector3.UP, q1, q0]) # top cap
	_cylinder = _arrays_mesh(vertices)
	return _cylinder


static func _box_mesh() -> ArrayMesh:
	if _box != null:
		return _box
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_box = ArrayMesh.new()
	_box.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
	return _box


static func _arrays_mesh(vertices: PackedVector3Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for index in range(0, vertices.size(), 3):
		var normal := (vertices[index + 1] - vertices[index]).cross(vertices[index + 2] - vertices[index]).normalized()
		normals[index] = normal
		normals[index + 1] = normal
		normals[index + 2] = normal
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
