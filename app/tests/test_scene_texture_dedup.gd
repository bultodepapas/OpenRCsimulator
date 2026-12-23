extends SceneTree
## The import step in addons/scene_texture_dedup: identical embedded textures share one resource, and textures that
## differ in any stored property stay separate.

const Dedup := preload("res://addons/scene_texture_dedup/post_import.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	var first := _material(_texture(Color.RED), _texture(Color.BLUE))
	var second := _material(_texture(Color.RED), _texture(Color.BLUE))
	var third := _material(_texture(Color.GREEN), null)
	var named := _texture(Color.RED)
	named.resource_name = "other"
	var fourth := _material(named, null)
	var override := _material(_texture(Color.RED), null)
	var scene := Node3D.new()
	var mesh := ArrayMesh.new()
	for material: Material in [first, second, third, fourth]:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	var body := MeshInstance3D.new()
	body.mesh = mesh
	scene.add_child(body)
	var detail := MeshInstance3D.new()
	detail.mesh = mesh
	detail.set_surface_override_material(0, override)
	body.add_child(detail)

	body.owner = scene
	detail.owner = scene
	_check("a saved scene with repeats is detected", _saved_repeats(scene) == 3)

	var pixels := second.albedo_texture.get_image().get_data()
	_check("three repeated slots are redirected", Dedup.share_textures(scene) == 3)
	_check("equal albedo textures share one resource", first.albedo_texture == second.albedo_texture)
	_check("equal normal textures share one resource", first.normal_texture == second.normal_texture)
	_check("override materials take part", override.albedo_texture == first.albedo_texture)
	_check("the shared texture keeps its pixels", second.albedo_texture.get_image().get_data() == pixels)
	_check("different pixels stay separate", third.albedo_texture != first.albedo_texture)
	_check("a different name stays separate", fourth.albedo_texture == named)
	_check("empty slots stay empty", third.normal_texture == null)
	_check("a second pass finds nothing to do", Dedup.share_textures(scene) == 0)
	_check("a saved shared scene is clean", _saved_repeats(scene) == 0)
	scene.free()
	print("Scene texture dedup: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## What check_scene_textures.gd sees: the scene after a trip through a binary file.
func _saved_repeats(scene: Node) -> int:
	var path := "user://scene-texture-dedup-%d.scn" % OS.get_process_id()
	var packed := PackedScene.new()
	if packed.pack(scene) != OK or ResourceSaver.save(packed, path) != OK: return -1
	var loaded := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	DirAccess.remove_absolute(path)
	if loaded == null: return -1
	var copy := loaded.instantiate()
	var repeats := Dedup.share_textures(copy)
	copy.free()
	return repeats


func _material(albedo: Texture2D, normal: Texture2D) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = albedo
	material.normal_texture = normal
	return material


func _texture(color: Color) -> PortableCompressedTexture2D:
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(color)
	var texture := PortableCompressedTexture2D.new()
	texture.create_from_image(image, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	return texture


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if condition: return
	_failures += 1
	printerr("FAIL: ", label)
