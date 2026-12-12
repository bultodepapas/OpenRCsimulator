## VQ-RT-F5: the ray-traced caster scene of one world (docs/plans/optional-ray-tracing.md §4.2).
## Producers register casters explicitly; nothing walks the scene tree per frame. The aircraft producer takes its
## caster set from the projected cue's bind-time shape, so the ray-traced aircraft and the cue always agree on what
## casts. Each rigid part is one BLAS, built once; per frame only instance transforms change and the TLAS is rebuilt.
## VQ-RT-S5: the static world producer adds a few world-space chunks (render/ray_tracing/static_casters.gd), each one
## BLAS built once and instanced with the identity transform in every frame.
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
## VQ-RT-S5: instance ids of static world chunks start here, apart from the aircraft's.
const STATIC_ID_BASE := 0x8000
## The engine's early-out accepts at most this many spheres; aircraft spheres come first.
const MAX_SPHERES := 4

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
## VQ-RT-S5: static world chunks, one world-space BLAS each, instanced with the identity transform.
var _static_chunks: Array[Dictionary] = [] # {blas, id, exclusive, triangles, units}
## Spheres of the static chunks, merged to at most three (render/ray_tracing/static_casters.gd), without and with the
## exclusive chunks.
var _static_spheres_shared: Array[Vector4] = []
var _static_spheres_all: Array[Vector4] = []
var static_nodes := 0
var static_triangles := 0
var static_error := ""
var world_generation := -1
## Set on the main thread before `snapshot`: whether chunks that are traced only while the projected field cues are
## off join this frame's scene.
var include_exclusive := false
var _static_report := {"admitted": [], "refused": []}
## Why the static world no longer joins any frame (set once on the main thread), or "".
var static_dropped := ""
## Set by `snapshot` if the static spheres ever did not fit beside the aircraft's: that frame traced no static chunk,
## and the owner must drop the static world.
var static_fit_failed := false
## The spheres of the frame the render thread committed last, for render-thread consumers (the composite).
var _committed_spheres: Array[Vector4] = []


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


## VQ-RT-S5, render thread: builds the static world's chunks prepared on the main thread by
## StaticCasters.prepare(StaticCasters.collect(field)) at flight load. The nodes were admitted and merged there in world
## space, because the scene tree is read on the main thread only; here each chunk becomes one BLAS, built once.
## Returns the number of admitted nodes, or -1 with `static_error` set (and `error` too when the device failed).
## Nothing is added on failure.
func bind_static(prepared: Dictionary, world_generation_id: int) -> int:
	if not ready():
		static_error = "registry not ready"
		return -1
	var chunks: Array = prepared.get("chunks", [])
	if not _static_chunks.is_empty():
		static_error = "static world already bound"
		return -1
	if _casters.size() + chunks.size() > MAX_INSTANCES:
		static_error = "static chunks exceed the scene capacity"
		return -1
	if str(prepared.get("error", "")) != "":
		static_error = str(prepared.error)
		return -1
	# Every static chunk must sit inside a sphere the engine receives, beside one sphere per aircraft.
	var static_spheres := maxi((prepared.get("spheres_all", []) as Array).size(), (prepared.get("spheres_shared", []) as Array).size())
	if _models.size() + static_spheres > MAX_SPHERES:
		static_error = "static spheres do not fit beside the aircraft's"
		return -1
	var added: Array[Dictionary] = []
	for chunk: Dictionary in chunks:
		var blas: RID = device.create_blas(chunk.geometry)
		if not blas.is_valid():
			error = device.error
			static_error = device.error
			for entry: Dictionary in added:
				device.free_owned(entry.blas)
			return -1
		added.append({"blas": blas, "id": STATIC_ID_BASE + added.size(), "exclusive": bool(chunk.exclusive),
			"triangles": int(chunk.triangles), "units": int(chunk.get("units", 0))})
	adopt_static(added, prepared, world_generation_id)
	return static_nodes


## Takes built chunk records ({blas, id, exclusive, triangles, units}) and the plan's spheres and counts. Split from
## bind_static so the per-frame paths can be tested without a RenderingDevice.
func adopt_static(chunks: Array[Dictionary], prepared: Dictionary, world_generation_id: int) -> void:
	_static_chunks = chunks
	_static_spheres_shared.assign(prepared.get("spheres_shared", []))
	_static_spheres_all.assign(prepared.get("spheres_all", []))
	static_nodes = (prepared.get("nodes", []) as Array).size()
	static_triangles = 0
	for chunk: Dictionary in chunks:
		static_triangles += int(chunk.triangles)
	triangles += static_triangles
	world_generation = world_generation_id
	static_error = ""
	var admitted: Array[String] = []
	admitted.assign(prepared.get("admitted_paths", []))
	var refused: Array[Dictionary] = []
	for entry: Dictionary in prepared.get("refused", []):
		refused.append({"path": str(entry.get("path", "")), "reason": str(entry.get("reason", ""))})
	_static_report = {"admitted": admitted, "refused": refused}
	generation += 1


## Which static nodes were admitted at bind and which were refused, with the reason: {admitted: [name],
## refused: [{path, reason}]}.
func static_report() -> Dictionary:
	return _static_report


## Main thread. Reads the transforms the renderer is about to draw and keeps them for `commit`.
## A caster whose model has left the tree or is hidden is omitted for this frame. Static world chunks join every
## frame unchanged, without any transform read; exclusive ones only while `include_exclusive` is set.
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
	# VQ-RT-S5: the static world follows the aircraft as at most three merged spheres, all or nothing: a chunk outside
	# every sphere would cast nothing while its nodes are out of the shadow maps. A large merged sphere makes more
	# receivers fall inside the early-out cone and trace; that is the accepted v1 cost, to be measured.
	var static_spheres: Array[Vector4] = _static_spheres_all if include_exclusive else _static_spheres_shared
	if not _static_chunks.is_empty() and static_dropped.is_empty():
		if spheres.size() + static_spheres.size() > MAX_SPHERES:
			static_fit_failed = true
		else:
			for chunk: Dictionary in _static_chunks:
				if include_exclusive or not bool(chunk.exclusive):
					instances.append({"blas": chunk.blas, "transform": Transform3D.IDENTITY, "id": int(chunk.id),
						"mask": CASTER_MASK})
			spheres.append_array(static_spheres)
	_pending = instances
	_pending_spheres = spheres
	return instances.size()


## The instance list and spheres of the last snapshot, as one frame. Hand both to `commit` so the render thread
## builds the TLAS from the very snapshot whose spheres the frame carries, even if a newer snapshot exists by then.
func frame() -> Dictionary:
	return {"instances": _pending, "spheres": _pending_spheres}


## Bounding spheres (centre xyz, radius): the registered aircraft first, then the static world's. On the main thread
## those of the last snapshot; on the render thread those of the last committed frame, matching the TLAS built.
## A receiver whose cone toward the light misses every sphere is lit without tracing; this early-out is exact (VQ-RT-F6).
func spheres() -> Array[Vector4]:
	return _pending_spheres if OS.get_thread_caller_id() == OS.get_main_thread_id() else _committed_spheres


## Render thread. Rebuilds the TLAS from `instances` (a frame from `frame`; the last snapshot when omitted). False
## means the previous TLAS content is not valid for this frame and consumers must not trace.
func commit(instances: Variant = null, frame_spheres: Variant = null) -> bool:
	if not ready():
		return false
	var list: Array = instances if instances is Array else _pending
	if not device.build_tlas(tlas, list):
		error = device.error
		return false
	_committed_instances = list.size()
	_committed_spheres.assign(frame_spheres if frame_spheres is Array else _pending_spheres)
	return true


## VQ-RT-S5, main thread: the static world joins no further frame (its BLAS are freed with the registry).
func drop_static(reason: String) -> void:
	if static_dropped.is_empty():
		static_dropped = reason if not reason.is_empty() else "dropped"


func describe() -> Dictionary:
	var shared := 0
	for chunk: Dictionary in _static_chunks:
		shared += 0 if bool(chunk.exclusive) else 1
	return {"ready": ready(), "error": error, "generation": generation, "casters": _casters.size(),
		"instances": _committed_instances, "triangles": triangles,
		"stream_bytes": device.stream_bytes if device != null else 0,
		"static": {"nodes": static_nodes, "chunks": _static_chunks.size(), "shared_chunks": shared,
			"triangles": static_triangles, "world_generation": world_generation, "include_exclusive": include_exclusive,
			"dropped": static_dropped, "fit_failed": static_fit_failed,
			"error": static_error}}


## Render thread. Frees every GPU object. The caller guarantees no submitted frame still uses them.
func release() -> void:
	if device != null:
		device.release()
	_casters.clear()
	_models.clear()
	# New arrays rather than clear(): a frame handed out by `frame` keeps its own contents.
	_pending = []
	_pending_spheres = []
	_committed_spheres = []
	_static_chunks.clear()
	_static_spheres_shared.clear()
	_static_spheres_all.clear()
	static_nodes = 0
	static_triangles = 0
	tlas = RID()
	triangles = 0
	_committed_instances = 0
	generation += 1
