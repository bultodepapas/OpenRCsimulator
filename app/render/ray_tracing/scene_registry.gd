## VQ-RT-F5: the ray-traced caster scene of one world (docs/plans/optional-ray-tracing.md §4.2).
## Producers register casters explicitly; nothing walks the scene tree per frame. The aircraft producer takes its
## caster set from the projected cue's bind-time shape, so the ray-traced aircraft and the cue always agree on what
## casts. Each rigid part is one BLAS, built once; per frame only instance transforms change and the TLAS is rebuilt.
##
## `snapshot` runs on the main thread after every presentation update of the frame and only reads transforms.
## `bind_*`, `commit` and `release` touch the GPU and must run on the render thread.
extends RefCounted

const Device := preload("res://render/ray_tracing/device.gd")
const SceneGeometry := preload("res://render/ray_tracing/scene_geometry.gd")

## Admitted instances use one fixed mask; native layer and cast-shadow rules are applied before admission.
const CASTER_MASK := 0x01
const MAX_INSTANCES := 256
## One aircraft's caster set above this is refused (VQ-RT-F6: 1.09 M triangles cost 170 MiB and 0.7 s to build).
const MAX_AIRCRAFT_TRIANGLES := 400_000
## Slack added to an aircraft's bounding sphere for articulated parts that leave the bind-time bounds.
const BOUNDS_REACH_M := 0.25

var device: RefCounted
var tlas: RID
var error := ""
## Increases whenever the caster set changes; consumers compare it to know their bindings are stale.
var generation := 0
var triangles := 0
var _casters: Array[Dictionary] = [] # {key, blas, model: WeakRef, node: WeakRef, bound, rest, id}
var _pending: Array = []
var _models: Array[Dictionary] = [] # {model: WeakRef, bounds: AABB}
var _pending_spheres: Array[Vector4] = []
var _committed_instances := 0


func setup(rd: RenderingDevice) -> bool:
	device = Device.new()
	if not device.setup(rd):
		error = device.error
		return false
	tlas = device.create_tlas(MAX_INSTANCES)
	if not tlas.is_valid():
		error = device.error
		return false
	return true


func ready() -> bool:
	return device != null and device.ready() and tlas.is_valid() and error == ""


## Registers a built aircraft from its projected-cue shape (Projected.collect after tag_articulation).
## Returns the number of casters added, or -1 with `error` set. Nothing is added on failure.
func bind_aircraft(model: Node3D, shape: Dictionary) -> int:
	if not ready():
		return -1
	var intake := SceneGeometry.from_shape(shape)
	if not intake.ok:
		error = "aircraft geometry rejected: " + str(intake.error)
		return -1
	if int(intake.triangles) > MAX_AIRCRAFT_TRIANGLES:
		error = "aircraft caster set has %d triangles, limit %d" % [int(intake.triangles), MAX_AIRCRAFT_TRIANGLES]
		return -1
	if _casters.size() + intake.casters.size() > MAX_INSTANCES:
		error = "caster count exceeds the scene capacity"
		return -1
	var added: Array[Dictionary] = []
	for caster: Dictionary in intake.casters:
		var blas: RID = device.create_blas(caster.geometry)
		if not blas.is_valid():
			error = device.error
			for entry: Dictionary in added:
				device.free_owned(entry.blas)
			return -1
		var path: NodePath = caster.path
		var node: Node3D = model if path.is_empty() else model.get_node_or_null(path) as Node3D
		added.append({"key": caster.key, "blas": blas, "model": weakref(model),
			"node": weakref(node) if node != null else null, "bound": node != null, "static": path.is_empty(),
			"rest": caster.rest, "id": _casters.size() + added.size(), "triangles": int(caster.geometry.triangles)})
	_casters.append_array(added)
	_models.append({"model": weakref(model), "bounds": shape.get("bounds", AABB())})
	triangles += int(intake.triangles)
	generation += 1
	return added.size()


## Main thread. Reads the transforms the renderer is about to draw and keeps them for `commit`.
## A caster whose model has left the tree or is hidden is omitted for this frame.
func snapshot() -> int:
	var instances := []
	for caster: Dictionary in _casters:
		var model := (caster.model as WeakRef).get_ref() as Node3D
		if model == null or not model.is_inside_tree() or not model.is_visible_in_tree():
			continue
		var pose := Transform3D.IDENTITY
		if not bool(caster.static):
			var node: Node3D = (caster.node as WeakRef).get_ref() as Node3D if caster.node != null else null
			if node == null:
				if bool(caster.bound):
					continue # a bound part that was freed no longer casts
				pose = caster.rest
			else:
				var visible := true
				var walk: Node = node
				while walk != model and walk != null:
					if walk is Node3D:
						visible = visible and (walk as Node3D).visible
						pose = (walk as Node3D).transform * pose
					walk = walk.get_parent()
				if walk != model:
					pose = caster.rest
				elif not visible:
					continue
		instances.append({"blas": caster.blas, "transform": model.global_transform * pose, "id": int(caster.id),
			"mask": CASTER_MASK})
	_pending = instances
	var spheres: Array[Vector4] = []
	for entry: Dictionary in _models:
		var model := (entry.model as WeakRef).get_ref() as Node3D
		if model == null or not model.is_inside_tree() or not model.is_visible_in_tree():
			continue
		var box: AABB = entry.bounds
		var pose := model.global_transform
		var centre := pose * box.get_center()
		var radius := 0.5 * (pose.basis * box.size).length() + BOUNDS_REACH_M
		spheres.append(Vector4(centre.x, centre.y, centre.z, radius))
	_pending_spheres = spheres
	return instances.size()


## Bounding spheres (centre xyz, radius) of the registered aircraft at the last snapshot. A receiver whose cone
## toward the light misses every sphere is lit without tracing; this early-out is exact (VQ-RT-F6).
func spheres() -> Array[Vector4]:
	return _pending_spheres


## Render thread. Rebuilds the TLAS from the last snapshot. False means the previous TLAS content is not valid
## for this frame and consumers must not trace.
func commit() -> bool:
	if not ready():
		return false
	if not device.build_tlas(tlas, _pending):
		error = device.error
		return false
	_committed_instances = _pending.size()
	return true


func describe() -> Dictionary:
	return {"ready": ready(), "error": error, "generation": generation, "casters": _casters.size(),
		"instances": _committed_instances, "triangles": triangles,
		"stream_bytes": device.stream_bytes if device != null else 0}


## Render thread. Frees every GPU object. The caller guarantees no submitted frame still uses them.
func release() -> void:
	if device != null:
		device.release()
	_casters.clear()
	_models.clear()
	_pending.clear()
	_pending_spheres.clear()
	tlas = RID()
	triangles = 0
	_committed_instances = 0
	generation += 1
