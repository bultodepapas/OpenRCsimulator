## Run with --path app after import. Generate a temporary resource for the Vulkan fixture.
extends SceneTree

const Prefabs := preload("res://scenery/prefabs.gd")
const MeshKit := preload("res://scenery/mesh_kit.gd")


func _initialize() -> void:
	var out := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	if not out.is_absolute_path() or not out.ends_with(".res") or FileAccess.file_exists(out):
		printerr("Expected a new absolute .res output")
		quit(2)
		return
	var kit := MeshKit.new()
	Prefabs.build("pavilion", kit, 1234, "temperate")
	var mesh := kit.to_mesh(StandardMaterial3D.new())
	if mesh.get_surface_count() != 1 or ResourceSaver.save(mesh, out) != OK:
		quit(1)
		return
	print("L5a pavilion ", kit.verts.size() / 3, " triangles ", kit.digest())
	quit(0)
