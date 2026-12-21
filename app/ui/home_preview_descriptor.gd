## Checked derivatives for the parked Home model. All inputs come from the accepted
## builder. A paint can change the mesh, transparency, mount hosts or contact pose.
extends RefCounted

const Projected := preload("res://render/projected_shadow.gd")
const Lights := preload("res://render/world/aircraft_lights.gd")
const ROOT := "res://assets/home_preview/"
const INDEX := ROOT + "catalog.res"
const STAMP := "res://home_preview_export.json"
const NativeTextures := preload("res://ui/home_native_texture_scene.gd")
const Detail := preload("res://render/scene_detail.gd")
const AircraftDetail := preload("res://render/aircraft_detail.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const SCHEMA := 4
const MIB := 1024 * 1024
const MAX_STARTUP_BYTES := 160 * MIB
const MAX_TRIANGLES := 550000
const MAX_RECORD_BYTES := 8 * 1024 * 1024

static var _installed: Dictionary
static var _record_hashes: Dictionary
static var _dev_approved := {}
static var _startup := {}
static var _startup_detail := ""
static var _startup_aircraft_detail := ""
static var _startup_verified := {}
static var compare_all := false # strict offline round-trip and qualification
static var _read_index := false
static var _fast_pack := false
static var _verified_meshes := {} # bounded import proofs; weak references do not pin resources
static var enabled := true


static func platform_key() -> String:
	return "%s/%s/%s/%s/%s" % [OS.get_name(), Engine.get_architecture_name(), RenderingServer.get_current_rendering_method(),
		RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name()]

static func format_key() -> String:
	return "%d:%s" % [SCHEMA, Engine.get_version_info().get("hash", "")]


static func _load_index() -> void:
	_read_index = true
	if not ResourceLoader.exists(INDEX): return
	var index := load(INDEX) as Resource
	if index == null or index.get_meta("recipe", "") != format_key() or index.get_meta("platform", "") != platform_key():
		return
	# Filter a private copy. Godot shares the Resource metadata with other readers.
	var entries: Dictionary = index.get_meta("appearances", {}).duplicate()
	if FileAccess.file_exists("res://project.binary"):
		if not index.get_meta("rendered", false) or not FileAccess.file_exists(STAMP): return
		var receipt: Variant = JSON.parse_string(FileAccess.get_file_as_string(STAMP))
		if not receipt is Dictionary or receipt.get("source", "") != index.get_meta("source", "") \
				or receipt.get("index_sha256", "") != FileAccess.get_sha256(INDEX):
			return
		# Only the offline fixture may compare provisional candidates against live builds.
		if not (receipt.get("qualifying", false) and compare_all):
			var approved: Dictionary = receipt.get("appearances", {})
			for key: String in entries.keys():
				if not entries[key].values().has(approved.get(key, "")):
					entries.erase(key)
		_fast_pack = true
	else:
		var verifier := load("res://addons/home_preview_export/source_digest.gd") as Script
		if verifier == null or index.get_meta("derive_code", "") != verifier.derive_digest(): return
		_dev_approved = index.get_meta("dev_approved", {})
	if index.get_meta("rendered", false):
		_startup = index.get_meta("startup", {})
		_startup_detail = index.get_meta("detail", "")
		_startup_aircraft_detail = index.get_meta("aircraft_detail", "")
	_record_hashes = index.get_meta("records", {})
	_installed = entries


static func lookup(id: String, paint: String, model: Dictionary, rotor: bool) -> Dictionary:
	if not enabled or OS.get_environment("OPENRC_HOME_LIVE_GEOMETRY") == "1" or built_is_custom(model):
		return {}
	if not _read_index:
		_load_index()
	var key := id + "#" + paint
	if not _installed.has(key):
		return {}
	if not _fast_pack and not compare_all:
		# Reading an imported mesh back while the field is drawing can stall the
		# GPU even if an idle offline proof was cheap. Packaged hits use no readback.
		var asset: Dictionary = model.get("model_manifest", {}).get("asset", {})
		if asset.get("kind") != "procedural" or not _dev_approved.has(key):
			return {}
	var expected: Dictionary = _installed[key]
	var start := Time.get_ticks_usec()
	var structure := geometry_key(model, rotor, false)
	var signature: String = expected.get(structure, "")
	if not _record_hashes.has(signature) or signature.length() != 64 or not signature.is_valid_hex_number(false):
		return {}
	# Source and manual/foreign exports still have to prove actual mesh contents.
	if not _fast_pack and geometry_key(model, rotor) != signature:
		return {}
	var path := ROOT + signature + ".res"
	var record := ResourceLoader.get_cached_ref(path)
	if record == null or not record.has_meta("_home_verified"):
		if not ResourceLoader.exists(path): return {}
		if not _fast_pack:
			var file := FileAccess.open(path, FileAccess.READ)
			if file == null or file.get_length() > MAX_RECORD_BYTES: return {}
			file.close()
			if FileAccess.get_sha256(path) != _record_hashes[signature]: return {}
		record = load(path) as Resource
		if record == null or record.get_meta("signature", "") != signature: return {}
		record.set_meta("_home_verified", true)
	var data: Dictionary = record.get_meta("geometry", {})
	if not data.has_all(["presentation", "extent", "shape"]) or data.presentation is not Dictionary or data.shape is not Dictionary:
		return {}
	var pose: Dictionary = data.presentation
	if not pose.has_all(["alignment", "bounds", "lift", "contacts", "grounded"]) or not pose.alignment is Basis or not pose.bounds is AABB:
		return {}
	if not pose.alignment.is_finite() or not pose.bounds.is_finite() or not is_finite(pose.lift) or not data.extent is Vector2 or not data.extent.is_finite():
		return {}
	if not data.shape.has_all(["bounds", "triangles"]) or not data.shape.bounds is AABB or not data.shape.bounds.is_finite():
		return {}
	for part: Dictionary in data.shape.get("parts", []):
		if not part.get("path") is NodePath or not model.root.get_node_or_null(part.path) is Node3D:
			return {}
	var result := data.duplicate()
	# Hold the resource inside this retained Home geometry; all paints with the
	# same receipt can now borrow its caster meshes from Godot's resource cache.
	result.descriptor = record
	result.descriptor_route = "packaged" if _fast_pack else "source_verified"
	result.descriptor_lookup_usec = Time.get_ticks_usec() - start
	return result


## Reserve one fixed slot per candidate. Leave space for transient work and
## undercounted deltas when the cook reuses an already loaded resource.
static func startup_charge(cpu: int, video: int) -> int:
	if cpu < 0 or video < 0 or cpu > MAX_STARTUP_BYTES or video > MAX_STARTUP_BYTES: return -1
	var charge := maxi(64 * MIB, 2 * (cpu + video) + 16 * MIB)
	return charge if charge <= MAX_STARTUP_BYTES else -1


## A covered, detached CPU build still uses the ordinary builder and its validation.
## A timing admits only the measured procedural appearance on this graphics profile.
static func startup_cost_usec(id: String, paint: String) -> int:
	var key := id + "#" + paint
	if not enabled or SkinQuality.mode != SkinQuality.FOLLOW or not _installed.has(key) \
			or not _startup.has(key) or Detail.level() != _startup_detail \
			or AircraftDetail.level() != _startup_aircraft_detail:
		return -1
	var row: Dictionary = _startup[key]
	var bytes := int(row.get("bytes", -1))
	if bytes <= 0 or bytes > MAX_STARTUP_BYTES: return -1
	if not _fast_pack and not _startup_verified.has(key):
		var valid := true
		for path: String in row.sources:
			if FileAccess.get_sha256(path) != row.sources[path]:
				valid = false
				break
		_startup_verified[key] = valid
	if not _fast_pack and not _startup_verified[key]: return -1
	return int(row.usec)


static func built_is_custom(model: Dictionary) -> bool:
	return model.has("custom_skin") or (model.root as Node).has_meta("skin_base_sha256")


## Prove local geometry equality, including paint-dependent casters. Hash geometry
## once per distinct backing mesh within this new build. A retained Home root never
## enters this path; a modified mesh in a newly built model must be rechecked.
static func geometry_key(model: Dictionary, rotor: bool, exact := true) -> String:
	var root := model.root as Node3D
	var prop: Node3D = model.get("main_rotor_pivot") if rotor else model.get("propeller")
	var roles := model.get("model_manifest", {}).get("bindings", {}).get("gear", {}).get("keys", {}) as Dictionary
	var gear := model.get("gear", {}) as Dictionary
	var wheels: Array = []
	for role: String in ["left", "right", "nose", "tail"]:
		var wheel: Node3D = gear.get(str(roles.get(role, role)))
		wheels.append(_stable_path(root, wheel) if wheel != null else NodePath())
	var inputs := [format_key(), model.has("vehicle"), rotor, wheels, model.get("skids", {}).values(),
		model.get("cg_model_m", Vector3.ZERO), _stable_path(root, prop) if prop != null else NodePath(),
		root.get_meta("light_anchors", {}).has("landing")]
	if not exact:
		inputs.append(Detail.level())
		if SkinQuality.mode != SkinQuality.FOLLOW:
			inputs.append(SkinQuality.signature())
		if root.has_meta("covering_sha256"): inputs.append(root.get_meta("covering_sha256"))
	var seen_meshes := {}
	var nodes := root.find_children("*", "Node3D", true, false)
	if root is MeshInstance3D: nodes.push_front(root)
	for item: Node in nodes:
		var node := item as Node3D
		var entry := [_stable_path(root, node), Transform3D.IDENTITY if node == root else node.transform, node.visible,
			bool(node.get_meta(Projected.ARTICULATED_META, false)), bool(node.get_meta(Projected.EXCLUDED_META, false)),
			bool(node.get_meta(Projected.ROTOR_META, false))]
		if node is MeshInstance3D:
			var instance := node as MeshInstance3D
			var mesh := instance.mesh
			entry.append(instance.get_aabb())
			entry.append(instance.cast_shadow)
			entry.append(Lights.is_mount_surface(instance, root))
			if mesh != null:
				if not seen_meshes.has(mesh):
					var digest := _mesh_digest(mesh) if exact else _mesh_structure(mesh)
					if digest.is_empty():
						return ""
					seen_meshes[mesh] = digest
				entry.append(seen_meshes[mesh])
				for surface in mesh.get_surface_count():
					entry.append(Projected.surface_casts(instance, surface))
		inputs.append(entry)
	return _digest(var_to_bytes(inputs))


## Unnamed procedural nodes receive process-global counters. Preserve their type,
## sibling index and every authored name while comparing two independent builds.
static func _stable_path(root: Node, node: Node) -> NodePath:
	var path := root.get_path_to(node)
	if "@" not in str(path): return path
	var names := PackedStringArray()
	while node != root:
		var name := str(node.name)
		names.append(("%s@%d" % [node.get_class(), node.get_index()]) if name.begins_with("@") else name)
		node = node.get_parent()
	names.reverse()
	return NodePath("/".join(names))


static func _mesh_structure(mesh: Mesh) -> String:
	var surface_info := [mesh.get_class(), mesh.get_surface_count(), NativeTextures.original_subresource_path(mesh.resource_path)]
	if mesh is ArrayMesh:
		for i in mesh.get_surface_count():
			surface_info.append([mesh.surface_get_primitive_type(i), mesh.surface_get_array_len(i),
				mesh.surface_get_array_index_len(i), mesh.surface_get_format(i)])
	return _digest(var_to_bytes(surface_info))


static func _forget_mesh(id: int) -> void:
	_verified_meshes.erase(id)


static func _mesh_digest(mesh: Mesh) -> String:
	# Builders treat imported backing meshes as immutable and paint private
	# overrides. Generated meshes and dynamic update buffers always get fresh proof.
	var cacheable := mesh is ArrayMesh and mesh.resource_path.begins_with("res://") and "::" in mesh.resource_path
	if cacheable:
		for index in mesh.get_surface_count():
			if (mesh as ArrayMesh).surface_get_format(index) & Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE:
				cacheable = false
				break
	var id := mesh.get_instance_id()
	var saved: Dictionary = _verified_meshes.get(id, {})
	if cacheable and not saved.is_empty() and saved.reference.get_ref() == mesh: return saved.digest
	if mesh.get_script() != null or (not mesh is ArrayMesh and not mesh is PrimitiveMesh):
		return ""
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes([mesh.get_class(), mesh.get_surface_count()]))
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		if arrays.size() != Mesh.ARRAY_MAX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			return ""
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
			indices = arrays[Mesh.ARRAY_INDEX]
		# ArrayMesh stores topology per surface. Each engine PrimitiveMesh subclass
		# defines its own topology, including PointMesh. Its class is in the digest.
		var topology := (mesh as ArrayMesh).surface_get_primitive_type(i) if mesh is ArrayMesh else -1
		hash.update(var_to_bytes([topology, positions.size(), indices.size()]))
		if not positions.is_empty(): hash.update(positions.to_byte_array())
		if not indices.is_empty(): hash.update(indices.to_byte_array())
	var digest := hash.finish().hex_encode()
	if cacheable:
		if _verified_meshes.size() >= 1024:
			_verified_meshes.erase(_verified_meshes.keys()[0])
		_verified_meshes[id] = {reference = weakref(mesh), digest = digest}
		var forget := _forget_mesh.bind(id)
		if not mesh.changed.is_connected(forget):
			mesh.changed.connect(forget, CONNECT_ONE_SHOT)
	return digest


static func _digest(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()
