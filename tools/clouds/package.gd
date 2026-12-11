# Package the C++ output as a compressed Image resource, or check the committed resource.
extends SceneTree

const Cache := preload("res://render/cloud_shadow_map.gd")
const SEED := 1253
const RECIPE := 1
const SIZE := 2048
const RESOURCE_SCENE_ID := "Image_cloud1253"
const REFERENCE_SAMPLES := 1024
const REFERENCE_TOLERANCE := 0.0003
const OUTPUT := "res://assets/sky/cloud-cache/1253.res"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var input := ""
	var output := OUTPUT
	var check := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--input="):
			input = arg.trim_prefix("--input=")
		elif arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		elif arg == "--check":
			check = true
		else:
			_fail("Unknown option: " + arg)
			return
	if input.is_empty() or not FileAccess.file_exists(input):
		_fail("An existing --input=<raw-rgh-file> is required")
		return
	var bytes := FileAccess.get_file_as_bytes(input)
	if bytes.size() != SIZE * SIZE * 4:
		_fail("Wrong raw tile length")
		return
	var expected := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGH, bytes)
	if expected == null or expected.is_empty():
		_fail("Cannot create tile image")
		return
	# Exercise the shader's independent CPU mirror, including edges and both channels.
	var worst := 0.0
	for i in REFERENCE_SAMPLES:
		var point := Vector2i((i * 457 + 23) % SIZE, (i * 997 + 31) % SIZE)
		if i == 0: point = Vector2i.ZERO
		if i == 1: point = Vector2i(SIZE - 1, SIZE - 1)
		if i == 2: point = Vector2i(0, SIZE - 1)
		if i == 3: point = Vector2i(SIZE - 1, 0)
		var actual := expected.get_pixel(point.x, point.y)
		var reference := Cache._reference_sample(SEED, point)
		if not is_finite(actual.r) or not is_finite(actual.g):
			_fail("Nonfinite pixel at " + str(point))
			return
		worst = maxf(worst, maxf(absf(actual.r - reference.r), absf(actual.g - reference.g)))
	if worst > REFERENCE_TOLERANCE:
		_fail("CPU mirror mismatch: max error %g > %g" % [worst, REFERENCE_TOLERANCE])
		return
	if check:
		if not ResourceLoader.exists(output, "Image"):
			_fail("Missing Image resource: " + output)
			return
		var existing: Image = ResourceLoader.load(output, "Image", ResourceLoader.CACHE_MODE_IGNORE) as Image
		if existing == null or existing.get_size() != Vector2i(SIZE, SIZE) \
				or existing.get_format() != Image.FORMAT_RGH or existing.has_mipmaps() \
				or existing.get_meta("cloud_seed", -1) != SEED \
				or existing.get_meta("cloud_recipe", -1) != RECIPE \
				or existing.get_data() != bytes:
			_fail("Stale or invalid cloud Image resource")
			return
		print("Cloud tile matches C++ and CPU mirror: ", output, " max_error=", worst)
		quit()
		return
	if not output.ends_with(".res"):
		_fail("Output must use .res")
		return
	var directory_error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output).get_base_dir())
	if directory_error != OK:
		_fail("Cannot create output directory: " + error_string(directory_error))
		return
	expected.set_meta("cloud_seed", SEED)
	expected.set_meta("cloud_recipe", RECIPE)
	# ResourceSaver otherwise invents a new local Image ID on every invocation.
	expected.resource_scene_unique_id = RESOURCE_SCENE_ID
	var error := ResourceSaver.save(expected, output, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		_fail("Cannot save cloud Image: " + error_string(error))
		return
	print("Cloud tile packaged: ", output, " max_error=", worst)
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
