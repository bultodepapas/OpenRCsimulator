## VQ-RTL-H3. Optional immutable two-layer comparison for the research editor.
## Only the ray-hit binding changes. Raster keeps the original texture and UVs.
extends RefCounted

const Finish := preload("res://aircraft/ugly_stik_finish.gd")
const CARBON := "res://assets/vehicle-paints/shared/carbon_twill_albedo.jpg"
const SVG_SHA := "7a10ef421643d5b5876e37cb57c7679b0b3d2919fabf49af69ba113ecb2b3a5a"
const CARBON_SHA := "6f825ef50cab7a7d12af2a4726aab8311fb96d574062397c27d984cdf64652a4"
# Pinned outputs of h3_pack_arrays.gd. Reject stale packs before allocating GPU storage.
const PAYLOADS := {
	"bc7": ["dcddcb21ce5ab78996cfcc749cbbb4c2b52125697643204cd4190b6a67b6e57a",
		"5c747dfb48de21aa37fdac2a5bf2e1c8e6975b52349b98c75a7e2fe16fd80005"],
	"rgba8": ["436772c7dcb5d166e0687f4697cf2fe862bba0d589ac336c081aae25be92c1ae",
		"3ea16086119aff7268530fda299134e9218383c223ef76ec50624643c239321e"],
}
var _atlas: Texture2DArray
var _bindings: Dictionary = {}
var _sources: Array[Texture2D] = []


static func images(directory: String, encoding: String) -> Array[Image]:
	var result: Array[Image] = []
	if not PAYLOADS.has(encoding) or not directory.is_absolute_path():
		return []
	var compressed := encoding == "bc7"
	for name: String in ["stik", "carbon"]:
		var path := directory.path_join(name + "_albedo." + encoding)
		var file := FileAccess.open(path, FileAccess.READ)
		if not file or file.get_length() != (349552 if compressed else 1398100):
			return []
		var payload := file.get_buffer(file.get_length())
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(payload)
		if digest.finish().hex_encode() != PAYLOADS[encoding][result.size()]:
			return []
		result.append(Image.create_from_data(512, 512, true,
			Image.FORMAT_BPTC_RGBA if compressed else Image.FORMAT_RGBA8, payload))
	return result


func bind(root: Node3D, directory: String, encoding: String) -> bool:
	if not root or not _bindings.is_empty() or not PAYLOADS.has(encoding):
		return false
	var selected := {}
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as BaseMaterial3D
			if not material or not material.albedo_texture or selected.has(material):
				continue
			if material.albedo_texture == Finish._atlas:
				selected[material] = 0
			elif material.albedo_texture.resource_path == CARBON:
				selected[material] = 1
	if selected.is_empty() or (0 in selected.values() and Finish.Appearance.SVG_SOURCE.sha256_text() != SVG_SHA) \
			or (1 in selected.values() and FileAccess.get_sha256(CARBON) != CARBON_SHA):
		return false
	var layers := images(directory, encoding)
	if layers.size() != 2:
		return false
	_atlas = Texture2DArray.new()
	if _atlas.create_from_images(layers) != OK:
		_atlas = null
		return false
	_publish(selected)
	return true


func _publish(selected: Dictionary) -> void:
	_bindings = selected
	for material: BaseMaterial3D in selected:
		var rid := material.get_rid()
		var source := material.albedo_texture
		if not _sources.has(source):
			_sources.append(source)
			source.changed.connect(release)
		RenderingServer.material_set_param(rid, &"openrc_rt_source", source.get_rid())
		RenderingServer.material_set_param(rid, &"openrc_rt_layer", selected[material])
		RenderingServer.material_set_param(rid, &"openrc_rt_baked", _atlas.get_rid())


func release() -> void:
	# An in-place update keeps the texture RID. Drop the baked copy immediately.
	for source in _sources:
		source.changed.disconnect(release)
	_sources.clear()
	for material: BaseMaterial3D in _bindings:
		var rid := material.get_rid()
		if RenderingServer.material_get_param(rid, &"openrc_rt_baked") == _atlas.get_rid():
			for key: StringName in [&"openrc_rt_baked", &"openrc_rt_layer", &"openrc_rt_source"]:
				RenderingServer.material_set_param(rid, key, null)
	_bindings.clear()
	_atlas = null
