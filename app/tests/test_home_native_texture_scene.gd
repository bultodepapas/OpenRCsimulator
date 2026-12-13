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
	if not FileAccess.file_exists(Native.INDEX):
		_check("an ordinary export or checkout needs no native data", Native.preferred(source) == source)
	if "--require-native" in OS.get_cmdline_user_args():
		var path := Native.preferred(source)
		_check("matching export selects verified scene for Home", path.begins_with(Native.ROOT))
		_check("flight keeps the portable resource path", Original.path_for("f4u-corsair-250", "three_tone") == source)
		_check("different source digest cannot use this native scene", Native.preferred(source, "bad") == source)
		_check("preview request and parked builder choose the same artifact", Original.home_path_for("f4u-corsair-250", "three_tone") == path)
		var parked := Home._build_model("f4u-corsair-250", "three_tone")
		_check("parked model uses verified native meshes", parked.has("root") and _uses(parked.root, path))
		if parked.has("root"): parked.root.free()
		parked.clear()
		var ordinary := Airplane.build("f4u-corsair-250", NAN, {}, "three_tone")
		_check("standard builder keeps the original meshes", ordinary.has("root") and _uses(ordinary.root, source))
		if ordinary.has("root"): ordinary.root.free()
	print("Home native textures: %d failed" % failed)
	quit(1 if failed else 0)


func _uses(model: Node3D, path: String) -> bool:
	for instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if instance.mesh != null and instance.mesh.resource_path.begins_with(path + "::"): return true
	return false


func _check(label: String, ok: bool) -> void:
	if not ok:
		failed += 1
		printerr("FAIL ", label)
