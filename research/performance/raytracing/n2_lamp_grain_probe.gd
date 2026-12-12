## VQ-RT-N2 probe: grain in the ray-traced shadow of a lamp that lights thin rails from close by.
## Run with the application as project on a lane engine started with
## rendering/openrc/ray_tracing/scene_queries=true:
##   <lane godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir> [--geometry=rails|station] [--scene=script|engine]
##       [--samples=<1..8>] [--stop=<m>] [--msaa=<0..3>] [--fixture=on] [--lamp=x,y,z]
## `rails`: four horizontal rails 2 cm square, 2 m long, and a wall behind them; the lamp stands just in front of and
## above the rails' end, so it lights their front and top faces from 0.1 to 2 m. `station`: the game's pilot station
## (render/pilot_station.gd, 1.5 x 1.2 x 0.75 m) with its lamp at the front corner, 0.8 m high, as
## render/world/field_lights.gd places it, and a wall 0.75 m in front of the lamp. `--fixture=on` puts a 6 cm box
## around the lamp (inside the stop distance). Every caster is traced, nothing is in a shadow map.
## `script` traces a world-space merged chunk built like the application's static world (static_casters.gd), `engine`
## the lane engine's own caster scene (patch 0006) built from the raster buffers.
## Each view is captured plain (no traced light) and traced. Nothing between the lamp and the sampled faces occludes,
## so traced must equal plain there: probe.json reports per region the luminance mean and variance of both and the
## share of pixels the trace darkens by more than 10 % ("dark") and their mean darkening.
extends SceneTree

const PilotStation = preload("res://render/pilot_station.gd")
const Registry = preload("res://render/ray_tracing/scene_registry.gd")
const SceneGeometry = preload("res://render/ray_tracing/scene_geometry.gd")
const StaticCasters = preload("res://render/ray_tracing/static_casters.gd")

const SETTLE := 10
const RAIL_HEIGHTS: Array[float] = [0.30, 0.45, 0.60, 0.75]
const RAIL_SIZE := 0.02

var _out := ""
var _geometry := "rails"
var _scene := "script"
var _samples := 4
var _stop := 0.20
var _msaa := Viewport.MSAA_4X
var _fixture := false
var _lamp_override: Variant = null
var _frame := 0
var _step := 0
var _wait := 0
var _casters: Array[MeshInstance3D] = []
var _registry: RefCounted
var _lamp: OmniLight3D
var _camera: Camera3D
var _views: Array = []
var _regions: Array = []
var _triangles := PackedVector3Array()
var _plain: Image
var _traced := false
var _gpu_ready := false
var _failed := ""
var _report := {"step": "VQ-RT-N2 lamp grain probe", "format": 1, "captures": []}


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			if _out.ends_with(".json"):
				_out = _out.get_base_dir()
		elif argument.begins_with("--geometry="):
			_geometry = argument.trim_prefix("--geometry=")
		elif argument.begins_with("--scene="):
			_scene = argument.trim_prefix("--scene=")
		elif argument.begins_with("--samples="):
			_samples = clampi(int(argument.trim_prefix("--samples=")), 1, 8)
		elif argument.begins_with("--stop="):
			_stop = maxf(float(argument.trim_prefix("--stop=")), 0.0)
		elif argument.begins_with("--msaa="):
			_msaa = clampi(int(argument.trim_prefix("--msaa=")), 0, 3) as Viewport.MSAA
		elif argument == "--fixture=on":
			_fixture = true
		elif argument.begins_with("--lamp="):
			var parts := argument.trim_prefix("--lamp=").split(",")
			if parts.size() == 3:
				_lamp_override = Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
	if _geometry not in ["rails", "station"] or _scene not in ["script", "engine"]:
		_failed = "unknown --geometry or --scene"


func _process(_delta: float) -> bool:
	_frame += 1
	if _failed != "":
		return _finish()
	if _frame == 3:
		if not (RenderingServer.has_method(&"openrc_rt_set_lights") and bool(RenderingServer.call(&"openrc_rt_is_available"))):
			_failed = "this engine has no ray-traced light shadows, or its scene queries are not enabled"
			return _finish()
		if _scene == "engine" and not RenderingServer.has_method(&"openrc_rt_set_engine_scene"):
			_failed = "this engine has no engine-owned caster scene"
			return _finish()
		_build_scene()
		if _failed != "":
			return _finish()
		if _scene == "script":
			RenderingServer.call_on_render_thread(_setup_gpu)
			RenderingServer.frame_pre_draw.connect(_pre_draw)
		else:
			for mesh: MeshInstance3D in _casters:
				RenderingServer.call(&"instance_set_openrc_rt_caster", mesh.get_instance(), true)
			RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
			RenderingServer.frame_pre_draw.connect(_pre_draw)
			_gpu_ready = true
		return false
	if _frame < 6 or not _gpu_ready:
		return _frame > 600
	if _wait > 0:
		_wait -= 1
		return false
	# Steps alternate: set a view and a mode, settle, capture.
	var total := _views.size() * 2
	if _step > 0:
		var done := _step - 1
		_capture(_views[done / 2], done % 2 == 1)
	if _step >= total:
		return _finish()
	var view: Dictionary = _views[_step / 2]
	_camera.fov = float(view.get("fov", 45.0))
	_camera.look_at_from_position(view.eye, view.target, Vector3.UP)
	_traced = _step % 2 == 1
	_step += 1
	_wait = SETTLE
	return false


func _build_scene() -> void:
	root.msaa_3d = _msaa
	var world := Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color(0.004, 0.006, 0.012)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color(0.10, 0.12, 0.18)
	settings.ambient_light_energy = 0.02
	settings.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.environment = settings
	world.add_child(environment)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.30, 0.36, 0.25)
	grass.roughness = 0.95
	ground.material_override = grass
	world.add_child(ground)

	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.62, 0.45, 0.28)
	wood.roughness = 0.7
	var plaster := StandardMaterial3D.new()
	plaster.albedo_color = Color(0.6, 0.6, 0.6)
	plaster.roughness = 0.9

	var lamp_position := Vector3.ZERO
	var wall_z := 0.0
	var wall_normal := 0.0
	if _geometry == "rails":
		# Rails along x in the plane z = 0; the lamp beyond the rails' left end, in front (-z) and above them.
		lamp_position = Vector3(-1.1, 0.85, -0.12)
		for height: float in RAIL_HEIGHTS:
			var rail := _box(world, Vector3(2.0, RAIL_SIZE, RAIL_SIZE), Vector3(0.0, height, 0.0), wood)
			_casters.append(rail)
		wall_z = 0.5
		wall_normal = -1.0
	else:
		var station: Node3D = PilotStation.build({"id": "pilot_station", "north": 0.0, "east": 0.0, "width": 1.5,
			"depth": 1.2, "height": 0.75})
		world.add_child(station)
		var mesh := station.get_node("Station") as MeshInstance3D
		_casters.append(mesh)
		# field_lights.gd: north 0.65, east -0.6, 0.8 m up (Frames.ned_to_render: x = east, z = -north).
		lamp_position = Vector3(-0.6, 0.8, -0.65)
		wall_z = -1.4
		wall_normal = 1.0
	if _lamp_override != null:
		lamp_position = _lamp_override
	var wall := _box(world, Vector3(3.0, 1.6, 0.05), Vector3(0.0, 0.8, wall_z - wall_normal * 0.025), plaster)
	_casters.append(wall)
	if _fixture:
		_casters.append(_box(world, Vector3(0.06, 0.06, 0.06), lamp_position + Vector3(0.0, 0.045, 0.0), plaster))

	_lamp = OmniLight3D.new()
	_lamp.position = lamp_position
	_lamp.omni_range = 4.5
	_lamp.light_energy = 0.6
	_lamp.light_color = Color(1.0, 0.85, 0.67)
	_lamp.shadow_enabled = false
	world.add_child(_lamp)
	for mesh: MeshInstance3D in _casters:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_camera = Camera3D.new()
	_camera.fov = 45.0
	world.add_child(_camera)
	_camera.current = true

	# Regions: points on lit faces at 0.3-1.0 m from the lamp that nothing occludes from it, and on the lit wall.
	var rail_points := PackedVector3Array()
	var rail_normals := PackedVector3Array()
	var wall_points := PackedVector3Array()
	var wall_normals := PackedVector3Array()
	var floor_points := PackedVector3Array()
	var floor_normals := PackedVector3Array()
	if _geometry == "rails":
		for height: float in RAIL_HEIGHTS:
			for i in 71:
				var x := lamp_position.x + 0.3 + 0.01 * i
				rail_points.append(Vector3(x, height, -RAIL_SIZE * 0.5 - 0.0002)) # front face
				rail_normals.append(Vector3.FORWARD)
				rail_points.append(Vector3(x, height + RAIL_SIZE * 0.5 + 0.0002, 0.0)) # top face
				rail_normals.append(Vector3.UP)
		for j in 10:
			for i in 30:
				wall_points.append(Vector3(-0.9 + 0.05 * i, 0.95 + 0.05 * j, wall_z - 0.0002))
				wall_normals.append(Vector3.FORWARD)
		_views = [
			{"name": "front", "eye": Vector3(-0.2, 2.4, -2.6), "target": Vector3(-0.4, 0.55, 0.0)},
			{"name": "close", "eye": Vector3(-0.5, 1.5, -1.2), "target": Vector3(-0.5, 0.6, 0.0)},
		]
	else:
		# Inner faces of the left side's boards (x = -0.7060, facing +x) and the top face of the front top rail.
		for y: float in [0.13, 0.2933, 0.4567, 0.62]:
			for i in 71:
				rail_points.append(Vector3(-0.715 + 0.0092, y, lamp_position.z + 0.3 + 0.01 * i))
				rail_normals.append(Vector3.RIGHT)
		for i in 71:
			rail_points.append(Vector3(lamp_position.x + 0.3 + 0.01 * i, 0.75 - 0.012 + 0.0002, -0.565))
			rail_normals.append(Vector3.UP)
		for j in 10:
			for i in 30:
				wall_points.append(Vector3(-1.3 + 0.08 * i, 0.9 + 0.06 * j, wall_z + 0.0002))
				wall_normals.append(Vector3.BACK)
		# The slab inside the station (top at 0.025 m), which the front barrier partly shadows.
		for j in 19:
			for i in 25:
				floor_points.append(Vector3(-0.6 + 0.05 * i, 0.0252, -0.45 + 0.05 * j))
				floor_normals.append(Vector3.UP)
		_views = [
			# The game's reproduction view (--look_az=20 --look_el=-55 --look_alt=3.5 from the station's centre).
			{"name": "game", "eye": Vector3(0.0, 3.5, 0.0), "target": Vector3(0.196, 2.681, -0.539), "fov": 50.0},
			{"name": "pilot", "eye": Vector3(0.35, 2.3, 1.6), "target": Vector3(-0.3, 0.45, -0.5)},
			{"name": "close", "eye": Vector3(0.3, 1.5, 0.4), "target": Vector3(-0.6, 0.45, -0.3)},
		]
	_regions = [{"name": "rails", "points": rail_points, "normals": rail_normals},
		{"name": "wall", "points": wall_points, "normals": wall_normals},
		{"name": "floor", "points": floor_points, "normals": floor_normals}]
	_report["scene"] = {"geometry": _geometry, "scene": _scene, "samples": _samples, "stop_m": _stop,
		"msaa": int(_msaa), "fixture": _fixture, "lamp": [lamp_position.x, lamp_position.y, lamp_position.z]}


func _box(parent: Node3D, size: Vector3, centre: Vector3, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	mesh.mesh = box
	mesh.position = centre
	parent.add_child(mesh)
	return mesh


## Script scene: every caster merged in world space into one chunk, as StaticCasters.prepare builds the static world.
func _setup_gpu() -> void:
	var rd := RenderingServer.get_rendering_device()
	_registry = Registry.new()
	if rd == null or not _registry.setup(rd):
		_failed = "registry setup: " + (_registry.error if rd != null else "no RenderingDevice")
		return
	var vertices := PackedVector3Array()
	for mesh: MeshInstance3D in _casters:
		vertices.append_array(StaticCasters.mesh_arrays(mesh, mesh.global_transform).vertices)
	var geometry := SceneGeometry.from_arrays(vertices)
	if not geometry.ok:
		_failed = "geometry: " + str(geometry.error)
		return
	var bounds: Array[AABB] = [geometry.bounds]
	var spheres := StaticCasters.merge_spheres(StaticCasters.bound_spheres(bounds))
	var prepared := {"chunks": [{"geometry": geometry, "exclusive": false, "triangles": int(geometry.triangles),
		"bounds": geometry.bounds, "units": _casters.size()}], "nodes": [], "spheres_shared": spheres,
		"spheres_all": spheres, "error": ""}
	if _registry.bind_static(prepared, 1) < 0:
		_failed = "bind_static: " + str(_registry.static_error)
		return
	_report["triangles"] = int(geometry.triangles)
	_gpu_ready = true


func _pre_draw() -> void:
	if not _gpu_ready or _failed != "":
		return
	if _scene == "script":
		_registry.snapshot()
		RenderingServer.call_on_render_thread(_commit)
		# No sun: a direction from below the ground matches no light.
		RenderingServer.call(&"openrc_rt_set_scene", _registry.tlas, Vector3.DOWN, 0.0, 1,
			PackedVector4Array(_registry.spheres()), _frame)
	else:
		RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.DOWN, 0.0, 1, PackedVector4Array(), _frame)
	var lights := PackedVector4Array()
	if _traced:
		var lamp := _lamp.global_position
		lights.append(Vector4(lamp.x, lamp.y, lamp.z, _stop))
	RenderingServer.call(&"openrc_rt_set_lights", lights, _samples)


func _commit() -> void:
	if not _registry.commit():
		_failed = "commit: " + _registry.error


func _capture(view: Dictionary, traced: bool) -> void:
	var image := root.get_texture().get_image()
	var label := "%s-%s" % [view.name, "traced" if traced else "plain"]
	if _out != "":
		image.save_png(_out.path_join(label + ".png"))
	var entry := {"name": label, "status": RenderingServer.call(&"openrc_rt_get_status")}
	if not traced:
		_plain = image
	elif _plain != null:
		entry["regions"] = {}
		for region: Dictionary in _regions:
			entry.regions[region.name] = _compare(_plain, image, region.points, region.normals)
	_report["captures"].append(entry)


## Luminance statistics of `points` (single pixels) in both images; only pixels the plain image shows lit count.
## `oracle_*`: the centre ray of the engine's positional-light query (same origin offset, same stop) cast on the CPU in
## float64 against the traced triangles; with --samples=1 a traced pixel should be dark exactly where it is blocked.
func _compare(plain: Image, traced: Image, points: PackedVector3Array, normals: PackedVector3Array) -> Dictionary:
	var plain_values: Array[float] = []
	var traced_values: Array[float] = []
	var dark := 0
	var darkening := 0.0
	var blocked := 0
	var agree := 0
	var grain := 0.0
	var grain_count := 0
	var seen := {}
	for index in points.size():
		var point := points[index]
		if _camera.is_position_behind(point):
			continue
		var pixel := _camera.unproject_position(point)
		var x := int(pixel.x)
		var y := int(pixel.y)
		if x < 0 or y < 0 or x >= plain.get_width() or y >= plain.get_height() or seen.has(Vector2i(x, y)):
			continue
		seen[Vector2i(x, y)] = true
		var a := plain.get_pixel(x, y).get_luminance()
		if a < 0.03:
			continue
		var b := traced.get_pixel(x, y).get_luminance()
		plain_values.append(a)
		traced_values.append(b)
		if b < 0.9 * a:
			dark += 1
			darkening += 1.0 - b / a
		# Grain: how far the traced/plain ratio of this pixel departs from the mean of its four lit neighbours. A smooth
		# shadow or penumbra gives about zero; per-pixel sampling noise does not.
		var ratio := b / a
		var around := 0.0
		var around_count := 0
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := Vector2i(x, y) + offset
			if n.x < 0 or n.y < 0 or n.x >= plain.get_width() or n.y >= plain.get_height():
				continue
			var na := plain.get_pixel(n.x, n.y).get_luminance()
			if na >= 0.03:
				around += traced.get_pixel(n.x, n.y).get_luminance() / na
				around_count += 1
		if around_count > 0:
			grain += absf(ratio - around / around_count)
			grain_count += 1
		var occluded := _oracle_blocked(point, normals[index])
		blocked += 1 if occluded else 0
		agree += 1 if occluded == (b < 0.5 * a) else 0
	var count := plain_values.size()
	return {"pixels": count, "plain": _stats(plain_values), "traced": _stats(traced_values),
		"dark_share": snappedf(float(dark) / maxf(count, 1), 0.0001),
		"dark_mean_loss": snappedf(darkening / maxf(dark, 1), 0.001),
		"grain": snappedf(grain / maxf(grain_count, 1), 0.0001), "traced_over_plain": snappedf(_sum(traced_values) / maxf(_sum(plain_values), 1e-6), 0.0001),
		"oracle_blocked_share": snappedf(float(blocked) / maxf(count, 1), 0.0001),
		"oracle_agreement": snappedf(float(agree) / maxf(count, 1), 0.0001)}


func _oracle_blocked(point: Vector3, normal: Vector3) -> bool:
	if _triangles.is_empty():
		for mesh: MeshInstance3D in _casters:
			_triangles.append_array(StaticCasters.mesh_arrays(mesh, mesh.global_transform).vertices)
	var light := _lamp.global_position
	var origin := point + normal * minf(0.004 + 0.002 * _camera.global_position.distance_to(point), 0.05)
	var to_light := light - origin
	var length := to_light.length()
	var t_max := length - 0.002 - _stop
	if t_max <= 0.01:
		return false
	var direction := to_light / length
	origin += direction * 0.002
	var low := origin.min(origin + direction * t_max)
	var high := origin.max(origin + direction * t_max)
	for i in range(0, _triangles.size(), 3):
		var a := _triangles[i]
		var b := _triangles[i + 1]
		var c := _triangles[i + 2]
		if minf(a.x, minf(b.x, c.x)) > high.x or maxf(a.x, maxf(b.x, c.x)) < low.x \
				or minf(a.y, minf(b.y, c.y)) > high.y or maxf(a.y, maxf(b.y, c.y)) < low.y \
				or minf(a.z, minf(b.z, c.z)) > high.z or maxf(a.z, maxf(b.z, c.z)) < low.z:
			continue
		var e1 := b - a
		var e2 := c - a
		var p := direction.cross(e2)
		var det := e1.dot(p)
		if absf(det) < 1e-12:
			continue
		var s := origin - a
		var u := s.dot(p) / det
		if u < 0.0 or u > 1.0:
			continue
		var q := s.cross(e1)
		var v := direction.dot(q) / det
		if v < 0.0 or u + v > 1.0:
			continue
		var t := e2.dot(q) / det
		if t > 0.0 and t < t_max:
			return true
	return false


func _sum(values: Array[float]) -> float:
	var total := 0.0
	for value in values:
		total += value
	return total


func _stats(values: Array[float]) -> Dictionary:
	if values.is_empty():
		return {"mean": 0.0, "variance": 0.0}
	var total := 0.0
	for value in values:
		total += value
	var mean := total / values.size()
	var spread := 0.0
	for value in values:
		spread += (value - mean) * (value - mean)
	return {"mean": snappedf(mean, 0.0001), "variance": snappedf(spread / values.size(), 0.000001)}


func _finish() -> bool:
	_report["failed"] = _failed
	if _registry != null:
		_report["registry"] = _registry.describe()
	_report["engine"] = Engine.get_version_info().string
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		var file := FileAccess.open(_out.path_join("probe.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_report, "\t"))
			file.close()
	var summary := []
	for capture: Dictionary in _report.captures:
		if capture.has("regions"):
			summary.append({capture.name: capture.regions})
	print("N2-RESULT ", "FAILED: " + _failed if _failed != "" else "ok", " ", JSON.stringify(summary))
	if RenderingServer.has_method(&"openrc_rt_set_lights"):
		RenderingServer.call(&"openrc_rt_set_lights", PackedVector4Array(), 1)
		RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.ZERO, 0.0, 1, PackedVector4Array(), 0)
	if _scene == "engine" and RenderingServer.has_method(&"openrc_rt_set_engine_scene"):
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
	if _registry != null:
		RenderingServer.call_on_render_thread(_registry.release)
	quit(0 if _failed == "" else 1)
	return true
