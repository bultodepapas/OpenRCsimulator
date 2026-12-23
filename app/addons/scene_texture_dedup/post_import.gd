## Godot's glTF importer builds a new Basis Universal texture for every material
## slot, even when the slots name the same glTF texture. The copies are byte-identical
## but are stored, loaded and uploaded separately. Point equal slots at one texture.
@tool
extends EditorScenePostImportPlugin


func _post_process(scene: Node) -> void:
	share_textures(scene)


## Returns how many material slots now use an earlier, identical texture.
static func share_textures(scene: Node) -> int:
	var materials := {}
	_collect_materials(scene, materials)
	var kept := {} # Content identity -> the one retained texture.
	var identities := {} # Texture instance -> content identity.
	var replaced := 0
	for material: Material in materials:
		for property: Dictionary in material.get_property_list():
			if property.type != TYPE_OBJECT or not property.usage & PROPERTY_USAGE_STORAGE: continue
			var texture := material.get(property.name) as PortableCompressedTexture2D
			# A saved scene names its own textures "file::id"; only separate files are left alone.
			if texture == null or not texture.is_built_in(): continue
			if not identities.has(texture): identities[texture] = _identity(texture)
			var identity: String = identities[texture]
			if identity.is_empty(): continue
			if not kept.has(identity):
				kept[identity] = texture
			elif kept[identity] != texture:
				material.set(property.name, kept[identity])
				replaced += 1
	return replaced


static func _collect_materials(node: Node, found: Dictionary) -> void:
	var geometry := node as GeometryInstance3D
	if geometry != null:
		for material: Material in [geometry.material_override, geometry.material_overlay]:
			if material != null: found[material] = true
	var instance := node as MeshInstance3D
	if instance != null and instance.mesh != null:
		for surface in instance.mesh.get_surface_count():
			for material: Material in [instance.mesh.surface_get_material(surface), instance.get_surface_override_material(surface)]:
				if material != null: found[material] = true
	for child in node.get_children(): _collect_materials(child, found)


## Every stored property except the resource's own address takes part, so textures that differ in name, size or data
## stay separate.
static func _identity(texture: PortableCompressedTexture2D) -> String:
	var state: Array = []
	for property: Dictionary in texture.get_property_list():
		if property.usage & PROPERTY_USAGE_STORAGE and property.name not in ["resource_path", "resource_scene_unique_id"]:
			state.append([property.name, texture.get(property.name)])
	var data: PackedByteArray = texture.get("_data")
	if data.is_empty(): return ""
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(state))
	return context.finish().hex_encode()
