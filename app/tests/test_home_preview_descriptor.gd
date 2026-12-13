extends SceneTree

const Descriptor := preload("res://ui/home_preview_descriptor.gd")
const Geometry := preload("res://ui/home_preview_geometry.gd")
const Presentation := preload("res://ui/home_presentation.gd")
const Home := preload("res://ui/home_scene.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Field := preload("res://data/field_loader.gd")
const Landscapes := preload("res://landscapes/catalog.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", label)

func _triangle(y: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO,Vector3(2,1,0), Vector3(1,y,0)])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func run() -> void:
	check(Descriptor.startup_charge(-1, 0) < 0, "unknown startup memory is ineligible")
	check(Descriptor.startup_charge(0, 0) > 0, "warm cook still reserves space")
	check(Descriptor.startup_charge(0, 90 * Descriptor.MIB) < 0, "GPU growth alone can reject advance construction")
	check(Descriptor.startup_charge(40 * Descriptor.MIB, 40 * Descriptor.MIB) < 0, "CPU and GPU costs share a slot")
	var root_node := Node3D.new()
	var body := MeshInstance3D.new()
	body.name = "Wing"
	body.mesh = _triangle(0.25)
	root_node.add_child(body)
	var model := {root = root_node, vehicle = "ground"}
	var key := Descriptor.geometry_key(model, false)
	check(not key.is_empty(), "expected a geometry receipt")
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.RED
	body.material_override = material
	check(key == Descriptor.geometry_key(model, false), "opaque recolor keeps geometry")
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	check(key != Descriptor.geometry_key(model, false), "glass changes the caster set")
	material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	body.mesh = _triangle(0.75)
	check(key != Descriptor.geometry_key(model, false), "same-bounds vertex edit invalidates the receipt")
	body.mesh = _triangle(0.25)
	body.visible = false
	check(key != Descriptor.geometry_key(model, false), "hidden receiver has distinct geometry")
	body.visible = true
	body.position.x = 1
	check(key != Descriptor.geometry_key(model, false), "relative pose is part of the receipt")
	body.position = Vector3.ZERO
	root_node.position = Vector3(9, 2, -5)
	check(key == Descriptor.geometry_key(model, false), "world placement is live and independent")
	root_node.free()
	# Verify the packaged derivatives, when installed, against newly built live references.
	var strict := "--require-prepared" in OS.get_cmdline_user_args()
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qualify-package="): out = arg.trim_prefix("--qualify-package=")
	var qualify := not out.is_empty()
	Descriptor.compare_all = strict or qualify
	if strict or qualify: check(ResourceLoader.exists(Descriptor.INDEX), "installed geometry index is required")
	if ResourceLoader.exists(Descriptor.INDEX):
		var index := load(Descriptor.INDEX) as Resource
		if not strict and not qualify and index.get_meta("platform", "") != Descriptor.platform_key():
			print("Home descriptor round-trip needs the cooked platform and renderer")
			_finish()
			return
		var entries: Dictionary = index.get_meta("appearances")
		var package := FileAccess.file_exists("res://project.binary") or OS.has_feature("template")
		if package and (strict or qualify):
			var costs := preload("res://ui/home_preview_costs.gd").new()
			check(costs.charge("res://assets/vehicle-paints/ugly-stik/silver_ace_albedo.png") > 0,
				"package can reserve a stock paint through its exported resource index")
		var stamp: Dictionary = {}
		if package and FileAccess.file_exists(Descriptor.STAMP):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(Descriptor.STAMP))
			if data is Dictionary: stamp = data
		var published: Dictionary = stamp.get("appearances", {})
		if qualify:
			check(package and bool(stamp.get("qualifying", false)), "qualification requires a provisional PCK")
		elif package:
			check(not stamp.get("qualifying", false) and not published.is_empty(), "package publishes a measured appearance set")
		var admitted := {}
		var records: Dictionary = index.get_meta("records")
		for signature: String in records:
			if package and not qualify and not published.values().has(signature): continue
			check(ResourceLoader.get_dependencies(Descriptor.ROOT + signature + ".res").is_empty(), "compact record is self-contained")
		print("Home descriptor inventory: ", entries.size(), " appearances, ", records.size(), " records, ",
			(index.get_meta("dev_approved", {}) as Dictionary).size(), " measured source admissions")
		var home := Home.new(Catalog.DEFAULT_ID, Field.DEFAULT_PATH, {}, {}, {}, Landscapes.DEFAULT_ID, "", true)
		var matches := 0
		var order := entries.keys()
		order.reverse() # prove reuse in a different construction order than the cook
		for expected: String in order:
			var ids := expected.split("#", true, 1)
			var built := Home._build_model(ids[0], ids[1])
			check(not built.is_empty(), expected + " builds")
			if built.is_empty(): continue
			if not built.has("vehicle"): Presentation.extend_gear(built)
			var saved := Descriptor.lookup(ids[0], ids[1], built, Catalog.is_rotorcraft(ids[0]))
			if strict or qualify:
				var measured: Dictionary = index.get_meta("startup", {}).get(expected, {})
				var cost := Descriptor.startup_cost_usec(ids[0], ids[1])
				if package and not qualify and not published.has(expected):
					check(cost == -1, expected + " unpublished appearance cannot start a CPU warm build")
				else:
					check(cost == int(measured.get("usec", -1)), expected + " procedural startup timing is profile-bound")
			var planned: Dictionary = entries[expected]
			if qualify:
				# PCK remaps can affect the render arrays even when names and counts match.
				# Require the exact source mesh proof as well as the round-trip derivatives.
				var exact := Descriptor.geometry_key(built, Catalog.is_rotorcraft(ids[0]))
				if not planned.values().has(exact): saved = {}
			if package and not qualify and not published.has(expected):
				check(saved.is_empty(), expected + " unapproved appearance uses live geometry")
			elif saved.is_empty() and (strict or qualify):
				var structure := Descriptor.geometry_key(built, Catalog.is_rotorcraft(ids[0]), false)
				print("Home descriptor live fallback ", expected, " structure=", planned.has(structure),
					" exact=", planned.values().has(Descriptor.geometry_key(built, Catalog.is_rotorcraft(ids[0]))))
			if not saved.is_empty():
				matches += 1
				var before := failures
				check(saved.descriptor_route == ("packaged" if package else "source_verified"), expected + " uses the expected proof")
				var pose := home._parked_pose(ids[0], built, {})
				var live := home._parked_geometry(built, pose, {})
				check(var_to_bytes(saved.presentation) == var_to_bytes(live.presentation), expected + " pose matches")
				check(saved.extent == live.extent and saved.shape.bounds == live.shape.bounds and
					saved.shape.triangles == live.shape.triangles, expected + " casing and bounds match")
				check(_same_shape(saved.shape, live.shape), expected + " caster vertices, path and rest match")
				if saved.has("prepared_light_layout"):
					var snapshot := Geometry.Snapshot.new(built.root)
					while not snapshot.advance(100000):
						pass
					check(not snapshot.failed and saved.prepared_light_layout == Geometry.compute(snapshot.data).layout,
						expected + " light fit matches live mounts and host order")
				if failures == before:
					admitted[expected] = str(saved.descriptor.get_meta("signature"))
			built.root.free()
			await process_frame
		check(entries.size() == order.size(), "runtime admission preserves the catalog inventory")
		var advertised := published.size() if package and not qualify else entries.size()
		if qualify:
			check(not admitted.is_empty(), "PCK has qualified geometry")
			if failures == 0:
				var file := FileAccess.open(out, FileAccess.WRITE) if not FileAccess.file_exists(out) else null
				check(file != null, "qualification output is a new writable file")
				if file != null:
					file.store_string(JSON.stringify({source = index.get_meta("source"),
						platform = Descriptor.platform_key(), index_sha256 = FileAccess.get_sha256(Descriptor.INDEX),
						appearances = admitted}))
					file.flush()
					check(file.get_error() == OK, "qualification receipt written")
					file.close()
		elif strict:
			check(matches > 0 and matches == advertised, "all advertised appearances must use their matching descriptor")
		print("Home descriptor matches ", matches, "/", advertised, " (", entries.size(), " source candidates)")
		home.free()
	_finish()


func _finish() -> void:
	print("Home preview descriptor: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _same_mesh(a: ArrayMesh, b: ArrayMesh) -> bool:
	if a == null or b == null: return a == b
	return a.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == b.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _same_shape(a: Dictionary, b: Dictionary) -> bool:
	if not _same_mesh(a.mesh, b.mesh): return false
	var left: Array = a.get("parts", [])
	var right: Array = b.get("parts", [])
	if left.size() != right.size(): return false
	for i in left.size():
		if left[i].path != right[i].path or left[i].rest != right[i].rest or left[i].bounds != right[i].bounds \
			or not _same_mesh(left[i].mesh, right[i].mesh):
			return false
	return true
