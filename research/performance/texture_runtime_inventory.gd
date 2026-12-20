# VQ-02a: read-only inventory of assigned resources, not draw-call residency.
extends RefCounted

var _seen: Dictionary = {} # Resource keys keep identities alive until the scan ends.
var _records: Array[Dictionary] = []
var _nodes := 0
var _include_surfaces := false
var _metadata_only := false
var _surfaces: Array[Dictionary] = []


## Match Home's build IDs, including the named airship default. Keep the original
## world probe usable against snapshots predating these stock providers.
func stock_selection(vehicle: String, skin: Variant, tier: String) -> Dictionary:
	var roster: Script = load("res://app_state/vehicle_roster.gd")
	var quality: Script = load("res://render/skin_quality.gd")
	if not roster.has(vehicle) or (tier != quality.FOLLOW and tier not in quality.TIERS):
		return {}
	var paints: Script = load("res://app_state/home_paints.gd")
	var cards: Array = paints.choices_for(vehicle, true)
	var ids: PackedStringArray = paints.build_ids(vehicle, cards)
	if ids.is_empty():
		ids.append("") # Factory-only models have no picker.
	var index := 0 if skin == null else ids.find(str(skin))
	if index < 0:
		return {}
	return {vehicle = vehicle, skin = ids[index], tier = tier,
		label = cards[index].label if not cards.is_empty() else roster.short_name(vehicle)}


func stock_case(selection: Dictionary, metadata_only: bool) -> Dictionary:
	var quality: Script = load("res://render/skin_quality.gd")
	var home: Script = load("res://ui/home_scene.gd")
	var previous: String = quality.mode
	quality.mode = selection.tier
	var tier: String = quality.level()
	var built: Dictionary = home._build_model(selection.vehicle, selection.skin)
	quality.mode = previous
	if not built.get("root") is Node3D:
		return {}
	var model: Node3D = built.root
	var inventory := scan(model, true, metadata_only)
	model.free()
	return {id = selection.vehicle, skin = selection.skin, label = selection.label,
		skin_quality = tier, inventory = inventory}


func scan(scene: Node, include_surfaces := false, metadata_only := false) -> Dictionary:
	_seen.clear()
	_records.clear()
	_nodes = 0
	_include_surfaces = include_surfaces
	_metadata_only = metadata_only
	_surfaces = []
	_visit_node(scene, str(scene.name))
	var textures: Array[Dictionary] = []
	var materials: Array[Dictionary] = []
	for record: Dictionary in _records:
		if record.kind == "texture":
			textures.append(record)
		elif record.kind == "material":
			materials.append(record)
	var links: Array[Dictionary] = []
	for record: Dictionary in _records:
		links.append({id = record.id, resource_type = record.resource_type, path = record.path, consumers = record.consumers})
	var result := {nodes = _nodes, resources = _records.size(), resource_links = links,
		textures = textures, materials = materials}
	if _include_surfaces:
		result.active_surfaces = _surfaces
	_seen.clear()
	return result


func _visit_node(node: Node, path: String) -> void:
	_nodes += 1
	_properties(node, path)
	if _include_surfaces and (node is MeshInstance3D or node is MultiMeshInstance3D):
		_active_surfaces(node, path)
	for child: Node in node.get_children():
		_visit_node(child, path + "/" + str(child.name))


func _active_surfaces(node: GeometryInstance3D, path: String) -> void:
	var mesh: Mesh
	if node is MeshInstance3D:
		mesh = node.mesh
	elif node is MultiMeshInstance3D and node.multimesh != null:
		mesh = node.multimesh.mesh
	if mesh == null:
		return
	for surface: int in mesh.get_surface_count():
		var active := node.material_override
		if node is MeshInstance3D:
			active = node.get_active_material(surface)
		elif active == null:
			active = mesh.surface_get_material(surface)
		var row := {node = path, surface = surface, material_id = null}
		if active != null:
			_resource(active, path + ":active[%d]" % surface)
			row.material_id = _records[_seen[active]].id
		_surfaces.append(row)


func _properties(object: Object, owner: String) -> void:
	for property: Dictionary in object.get_property_list():
		if not (int(property.usage) & PROPERTY_USAGE_STORAGE) or property.name == "script":
			continue
		# Do not read mesh buffers, pixel data or unrelated scalar state.
		if int(property.type) in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY]:
			_value(object.get(property.name), owner + ":" + str(property.name), 0)


func _value(value: Variant, consumer: String, depth: int) -> void:
	if value is Resource:
		_resource(value, consumer)
	elif depth < 8 and value is Array:
		for i: int in range(value.size()):
			_value(value[i], consumer + "[%d]" % i, depth + 1)
	elif depth < 8 and value is Dictionary:
		for key: Variant in value:
			_value(value[key], consumer + "[%s]" % str(key), depth + 1)


func _resource(resource: Resource, consumer: String) -> void:
	if resource is Script:
		return
	if _seen.has(resource):
		var existing: Dictionary = _records[_seen[resource]]
		if not consumer in existing.consumers:
			existing.consumers.append(consumer)
		return
	var index := _records.size()
	_seen[resource] = index
	var record := {id = "r%d" % index, kind = "resource", resource_type = resource.get_class(),
		path = resource.resource_path, consumers = [consumer]}
	_records.append(record)
	if resource is Texture:
		record.kind = "texture"
		_texture(resource, record)
		# Atlas and proxy sources remain independently visible; bytes are not summed.
		if resource is AtlasTexture:
			record.region = str(resource.region)
			if resource.atlas != null:
				_resource(resource.atlas, record.id + ":atlas")
		return
	if resource is Mesh:
		for surface: int in range(resource.get_surface_count()):
			var material: Material = resource.surface_get_material(surface)
			if material != null:
				_resource(material, record.id + ":surface[%d]" % surface)
		return
	if resource is Material:
		record.kind = "material"
		if _include_surfaces:
			record.name = resource.resource_name
		if resource is BaseMaterial3D:
			if _include_surfaces:
				record.albedo = resource.albedo_color.to_html()
				record.transparency = resource.transparency
				record.roughness = resource.roughness
				record.metallic = resource.metallic
				record.normal_enabled = resource.normal_enabled
			record.texture_filter = resource.texture_filter
			record.texture_repeat = resource.texture_repeat
			record.roughness_texture_channel = resource.roughness_texture_channel
			record.metallic_texture_channel = resource.metallic_texture_channel
			record.ao_texture_channel = resource.ao_texture_channel
		if resource is ShaderMaterial and resource.shader != null:
			record.shader_path = resource.shader.resource_path
			record.shader_code_sha256 = resource.shader.code.sha256_text()
			record.sampler_bindings = []
			# Shader.get_shader_uniform_list() hides uniforms with default textures.
			var uniforms := [] if _metadata_only else RenderingServer.get_shader_parameter_list(resource.shader.get_rid())
			for uniform: Dictionary in uniforms:
				if not int(uniform.type) in [TYPE_OBJECT, TYPE_RID] or not "Texture" in str(uniform.hint_string):
					continue
				var name: String = uniform.name
				var texture: Variant = resource.get_shader_parameter(name)
				var source := "material"
				if texture == null:
					texture = resource.shader.get_default_texture_parameter(name)
					source = "shader_default"
				var binding := {uniform = name, source = source, status = "unbound_or_engine_default"}
				if texture is Texture:
					_resource(texture, record.id + ":uniform/" + name)
					binding.status = "assigned"
					binding.texture_id = _records[_seen[texture]].id
				record.sampler_bindings.append(binding)
	_properties(resource, record.id)


func _texture(texture: Texture, record: Dictionary) -> void:
	record.image_status = "unsupported_texture_class"
	if not texture is Texture2D:
		return
	record.width = texture.get_width()
	record.height = texture.get_height()
	if _metadata_only:
		record.image_status = "metadata_only"
		return
	if texture is ViewportTexture:
		record.image_status = "viewport_readback_excluded"
		return
	var image: Image = texture.get_image()
	if image == null or image.is_empty():
		record.image_status = "unavailable"
		return
	var data := image.get_data()
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(data)
	record.image_status = "read"
	record.image_width = image.get_width()
	record.image_height = image.get_height()
	record.image_format = image.get_format()
	record.image_compressed = image.is_compressed()
	record.has_mipmaps = image.has_mipmaps()
	record.mipmap_count = image.get_mipmap_count()
	record.cpu_image_bytes = data.size()
	record.image_sha256 = hash_context.finish().hex_encode()
