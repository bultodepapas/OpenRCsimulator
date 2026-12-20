## The target-specific serialized scene belongs only to Home; flight loads the GLB.
extends SceneTree

const Native := preload("res://ui/home_native_texture_scene.gd")
const Home := preload("res://ui/home_scene.gd")
const Airplane := preload("res://render/airplane.gd")
const Original := preload("res://ui/home_preview_resources.gd")
var failed := 0


func _initialize() -> void:
	var device := {engine = "revision", os = "macOS", arch = "arm64", renderer = "mobile", driver = "metal",
		adapter = "Apple M1", api = "3.1", formats = ["astc", "etc2"]}
	var receipt := device.duplicate()
	receipt.formats = [Image.FORMAT_ASTC_4x4, Image.FORMAT_ETC2_RA_AS_RG]
	_check("exact device and all sampled format families", Native.matches(receipt, device))
	for key: String in Native.DEVICE_KEYS:
		var other := device.duplicate()
		other[key] = "different"
		_check("different " + key + " keeps portable scene", not Native.matches(receipt, other))
	var missing := device.duplicate()
	missing.formats = ["astc"]
	_check("missing a required texture format keeps the portable scene", not Native.matches(receipt, missing))
	var source := Original.path_for("f4u-corsair-250", "three_tone")
	_check("original GLB path remains available", source.ends_with(".glb"))
	_check("startup keeps the selected Corsair livery", Original.startup_path_for("f4u-corsair-250", source) == Native.preferred(source))
	var engine := preload("res://aircraft/ugly_stik_equipment.gd").ENGINE_SCENE_PATH
	_check("the procedural Stik warms its engine only on startup", ResourceLoader.exists(engine)
		and Original.startup_path_for(Airplane.STIK_ID, "") == engine
		and Original.path_for(Airplane.STIK_ID).is_empty() and Original.home_path_for(Airplane.STIK_ID).is_empty())
	_check("other procedural airframes skip engine loading", Original.startup_path_for("gp-extra-300s-60", "").is_empty())
	if not FileAccess.file_exists(Native.INDEX):
		_check("an ordinary export or checkout needs no native data", Native.preferred(source) == source)
	if "--require-native" in OS.get_cmdline_user_args():
		var path := Native.preferred(source)
		_check("matching export selects verified scene for Home", path.begins_with(Native.ROOT))
		_check("flight keeps the portable resource path", Original.path_for("f4u-corsair-250", "three_tone") == source)
		_check("different source digest cannot use this native scene", Native.preferred(source, "bad") == source)
		_check("preview request and parked builder choose the same artifact", Original.home_path_for("f4u-corsair-250", "three_tone") == path)
		if path.begins_with(Native.ROOT): _check_sharing(source, path)
		var parked := Home._build_model("f4u-corsair-250", "three_tone")
		_check("parked model uses verified native meshes", parked.has("root") and _uses(parked.root, path))
		if parked.has("root"): parked.root.free()
		parked.clear()
		var ordinary := Airplane.build("f4u-corsair-250", NAN, {}, "three_tone")
		_check("standard builder keeps the original meshes", ordinary.has("root") and _uses(ordinary.root, source))
		if ordinary.has("root"): ordinary.root.free()
	print("Home native textures: %d failed" % failed)
	quit(1 if failed else 0)


# This fixture has repeated embedded images across multiple materials. Count
# resources after a real package load, independently of the cook receipt.
func _check_sharing(source: String, path: String) -> void:
	var original := _material_textures(source)
	var native := _material_textures(path)
	_check("material slots preserved", original.size() == native.size() and not native.is_empty())
	var before := {}
	var after := {}
	var bytes := 0
	for slot: String in native:
		if not original.has(slot):
			_check("unexpected material slot " + slot, false)
			continue
		var portable: PortableCompressedTexture2D = original[slot]
		var texture: PortableCompressedTexture2D = native[slot]
		before[portable] = true
		var image := texture.get_image()
		var reference := portable.get_image()
		if image == null or reference == null:
			_check("missing renderer readback at " + slot, false)
			continue
		_check("identical sampled texture at " + slot, image.get_format() == reference.get_format() \
			and image.get_size() == reference.get_size() and image.get_mipmap_count() == reference.get_mipmap_count() \
			and texture.size_override == portable.size_override and image.get_data() == reference.get_data())
		if not after.has(texture):
			after[texture] = true
			bytes += image.get_data_size()
	_check("duplicate material textures share one resource", after.size() < before.size())
	var scene := FileAccess.open(path, FileAccess.READ)
	_check("charge covers each distinct texture once", scene != null \
		and Native.charge(path) == 3 * (scene.get_length() + bytes) + 1024 * 1024)


func _material_textures(path: String) -> Dictionary:
	var slots := {}
	var scene := load(path) as PackedScene
	if scene == null: return slots
	var model := scene.instantiate()
	if model == null: return slots
	for instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if instance.mesh == null: continue
		for index in instance.mesh.get_surface_count():
			var material := instance.get_active_material(index) as BaseMaterial3D
			if material == null: continue
			for property: Dictionary in material.get_property_list():
				if not (int(property.usage) & PROPERTY_USAGE_STORAGE): continue
				var texture: Variant = material.get(property.name)
				if texture is PortableCompressedTexture2D:
					slots["%s/%d/%s" % [model.get_path_to(instance), index, property.name]] = texture
	model.free()
	return slots


func _uses(model: Node3D, path: String) -> bool:
	for instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if instance.mesh != null and instance.mesh.resource_path.begins_with(path + "::"): return true
	return false


func _check(label: String, ok: bool) -> void:
	if not ok:
		failed += 1
		printerr("FAIL ", label)
