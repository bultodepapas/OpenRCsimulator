## LGT-12: the Club turf is cut so that every fixed night lamp reaches it on the renderers that limit lamps per mesh.
extends SceneTree

const Flight := preload("res://main.gd")
const Conditions := preload("res://render/world/conditions.gd")
const GroundTiles := preload("res://render/ground_tiles.gd")
const Horizon := preload("res://render/horizon.gd")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
## RendererSceneRenderRD's fixed limit on Mobile, per lamp type and mesh.
const MOBILE_LIMIT := 8
const NEAR_RADIUS_M := 800.0

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("FAIL " + what)


func _run() -> void:
	_geometry()
	await _lamps()
	print("ground tiles: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _geometry() -> void:
	var whole: Mesh = Horizon.split_far(NEAR_RADIUS_M, 8).inner
	var cut: Dictionary = GroundTiles.split(whole)
	_check(not cut.is_empty(), "the Club turf can be cut")
	if cut.is_empty():
		return
	var pieces: Array = [cut.outer] + cut.tiles
	_check(pieces.size() == GroundTiles.WEDGES + (GroundTiles.EDGES_X.size() - 1) * (GroundTiles.EDGES_Z.size() - 1), "piece count")
	var area := 0.0
	var facing_up := true
	var edges := {}
	for piece: ArrayMesh in pieces:
		var arrays := piece.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			var corner: Array[Vector3] = [vertices[indices[i]], vertices[indices[i + 1]], vertices[indices[i + 2]]]
			var normal := (corner[1] - corner[0]).cross(corner[2] - corner[0])
			facing_up = facing_up and normal.y < 0.0 # Godot's front faces are clockwise
			area += absf(normal.y) * 0.5
			for k in 3:
				var a := corner[k].snapped(Vector3.ONE * 0.001)
				var b := corner[(k + 1) % 3].snapped(Vector3.ONE * 0.001)
				edges[[a, b]] = int(edges.get([a, b], 0)) + 1
	_check(facing_up, "every face looks up")
	var open := 0
	var doubled := 0
	for edge: Array in edges:
		doubled += int(edges[edge] > 1)
		if not edges.has([edge[1], edge[0]]) and Vector2(edge[0].x, edge[0].z).length() < NEAR_RADIUS_M - 1.0:
			open += 1
	_check(open == 0, "no gap or T-junction inside the turf (%d open edges)" % open)
	_check(doubled == 0, "no overlapping faces (%d)" % doubled)
	var before := 0.0
	var faces := whole.get_faces()
	for i in range(0, faces.size(), 3):
		before += absf((faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).y) * 0.5
	_check(absf(area - before) < before * 1e-5, "same ground area (%.1f, was %.1f m²)" % [area, before])
	_check(GroundTiles.split(null).is_empty() and GroundTiles.split(BoxMesh.new()).is_empty(), "other meshes stay whole")


func _lamps() -> void:
	var paired := int(ProjectSettings.get_setting_with_override("rendering/limits/opengl/max_lights_per_object"))
	LightingPolicy.reduced_flashes = false
	Conditions.session_preset = "night"
	var flight := Flight.new()
	flight.interactive_start = true
	flight.user_args = PackedStringArray(["--soundscape=off"])
	flight.start_choice = Flight.FlightSession.START_RUNWAY
	root.add_child(flight)
	flight.set_night_options("club", true, "auto")
	await process_frame
	await process_frame
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	var unknown: Array[String] = []
	for light: Light3D in flight.find_children("*", "Light3D", true, false):
		if not light is DirectionalLight3D and not light.has_meta("lamp"):
			unknown.append(str(flight.get_path_to(light)))
	_check(unknown.is_empty(), "every lamp in the night world comes from the lamp table: %s" % str(unknown))
	var lamps: Array[Dictionary] = []
	for light: Light3D in flight.find_children("*", "Light3D", true, false):
		if light is DirectionalLight3D or not light.is_visible_in_tree():
			continue
		lamps.append({light = light, box = light.global_transform * _box(light),
			fixed = not flight._airplane.root.is_ancestor_of(light)})
	_check(lamps.size() > 40, "the night field is lit (%d lamps)" % lamps.size())
	var turf: Array[Node] = flight.find_children("rough*", "MeshInstance3D", true, false)
	_check(turf.size() > GroundTiles.WEDGES, "this renderer gets the cut turf")
	for piece: MeshInstance3D in turf:
		var box := piece.global_transform * piece.get_aabb()
		var all := Vector2i.ZERO # (omni, spot)
		var fixed := Vector2i.ZERO
		for lamp in lamps:
			if box.intersects(lamp.box):
				var kind := Vector2i(0, 1) if lamp.light is SpotLight3D else Vector2i(1, 0)
				all += kind
				fixed += kind if lamp.fixed else Vector2i.ZERO
		_check(maxi(all.x, all.y) <= paired, "%s: %s lamps with the aircraft, Compatibility draws %d of each type" % [piece.name, all, paired])
		_check(maxi(fixed.x, fixed.y) <= MOBILE_LIMIT, "%s: %s fixed lamps, Mobile draws %d of each type" % [piece.name, fixed, MOBILE_LIMIT])
	flight.queue_free()
	await process_frame


## The box the engine pairs lamps with (RendererRD/GLES3 LightStorage::light_get_aabb).
static func _box(light: Light3D) -> AABB:
	if light is SpotLight3D:
		var reach: float = light.spot_range
		var half := minf(tan(deg_to_rad(light.spot_angle)) * reach, reach)
		return AABB(Vector3(-half, -half, -reach), Vector3(half * 2.0, half * 2.0, reach))
	var radius: float = (light as OmniLight3D).omni_range
	return AABB(Vector3.ONE * -radius, Vector3.ONE * radius * 2.0)
