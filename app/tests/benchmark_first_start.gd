## LGT-26: how long the first flight of a fresh install waits for shaders, with the cloud shade shaders prepared as the
## brand intro does it. Give each cold run an empty HOME and shader cache, or the graphics driver remembers:
##
##   T=$(mktemp -d); HOME=$T XDG_CACHE_HOME=$T/cache __GL_SHADER_DISK_CACHE_PATH=$T \
##     godot --path app --rendering-method forward_plus --script res://tests/benchmark_first_start.gd
##
## Run it again with the same folders for a later start. `--prime=0` leaves the preparation out, `--shade=0` cloud shade.
## `--record=/abs/cloud_shade_shaders.json` also opens the worlds that a new player meets first and writes the list for
## the preparation. Take that list with `--prime=0`, after a change to materials or lit shaders.
## Needs a display. Nothing here steps the simulation.
extends SceneTree

const Shaders := preload("res://render/world/cloud_shade_shaders.gd")
const Primer := preload("res://render/world/cloud_shade_primer.gd")
const FRAMES := 12

var _prime := true
var _record := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("benchmark_first_start needs a display")
		quit(2)
		return
	for arg: String in OS.get_cmdline_user_args():
		match arg.get_slice("=", 0):
			"--shade": Shaders.enabled = arg.get_slice("=", 1) != "0"
			"--prime": _prime = arg.get_slice("=", 1) != "0"
			"--record": _record = arg.get_slice("=", 1)
	root.size = Vector2i(1920, 1080)
	root.msaa_3d = Viewport.MSAA_4X
	await process_frame
	var began := Time.get_ticks_msec()
	var longest := 0.0
	if _prime:
		Primer.start(self)
		await process_frame
		while root.has_node(NodePath(Primer.NODE)):
			var at := Time.get_ticks_usec()
			await process_frame
			longest = maxf(longest, (Time.get_ticks_usec() - at) / 1000.0)
	var primed := Time.get_ticks_msec()
	# Loaded here and not by preload(), as the intro does: models must come after the preparation.
	var flight := _flight("club_field")
	var loaded := Time.get_ticks_msec()
	root.add_child(flight)
	if not flight.startup_error.is_empty() or flight.session == null:
		printerr("flight: ", flight.startup_error)
		quit(1)
		return
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	var built := Time.get_ticks_msec()
	var frames := []
	for i in FRAMES:
		var at := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		frames.append(snappedf((Time.get_ticks_usec() - at) / 1000.0, 0.1))
	var reasons := {}
	for rid: RID in Shaders.handled:
		var why := str(Shaders.handled[rid])
		reasons[why] = reasons.get(why, 0) + 1
	print("FIRST_START ", JSON.stringify({renderer = RenderingServer.get_current_rendering_method(),
		device = RenderingServer.get_video_adapter_name(), natural = Shaders.SkyLight.enabled, shade = Shaders.enabled,
		prime_ms = primed - began, prime_longest_frame_ms = snappedf(longest, 0.1), prepared = Shaders.kept.size(),
		load_ms = loaded - primed, build_ms = built - loaded, first_two_ms = snappedf(frames[0] + frames[1], 0.1),
		total_ms = snappedf(built - began + frames[0] + frames[1], 1.0), frames_ms = frames, handled = reasons,
		not_prepared = Shaders._copies.size(), pipelines = {
			mesh = Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH),
			surface = Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE),
			draw = Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW),
			specialization = Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)}}))
	var shaders := {}
	var materials := {}
	_collect(shaders, materials)
	flight.free()
	if not _record.is_empty():
		await _other_worlds(shaders, materials)
		_write(shaders, materials)
	await process_frame
	quit()


func _flight(site: String) -> Node:
	var flight: Node = load("res://main.gd").new()
	flight.interactive_start = true
	flight.user_args = PackedStringArray(["--soundscape=off"])
	flight.start_choice = flight.FlightSession.START_RUNWAY
	flight.landscape_id = site
	flight.sky_config = load("res://environment/sky_appearance_config.gd").for_preset("fair_cumulus")
	return flight


## Home, the second field by night, a drone and a truck.
func _other_worlds(shaders: Dictionary, materials: Dictionary) -> void:
	for id: String in ["home", "green_paradise", "res://vehicles/multirotor/multirotor_scene.gd", "res://vehicles/ground/ground_scene.gd"]:
		var world: Node
		load("res://render/world/conditions.gd").session_preset = "night" if id == "green_paradise" else ""
		match id:
			"home": world = load("res://ui/home_scene.gd").new()
			"green_paradise": world = _flight(id)
			_:
				world = load(id).new()
				world.enable_audio = false
		root.add_child(world)
		for i in FRAMES:
			await RenderingServer.frame_post_draw
		_collect(shaders, materials)
		world.free()
		print("recorded ", id, ": ", shaders.size(), " shaders, ", materials.size(), " built-in materials")


## Everything that dress() met. Built-in materials are kept as their switches, which decide the shader text.
func _collect(shaders: Dictionary, materials: Dictionary) -> void:
	for shader: RID in Shaders._due:
		var keep: Resource = Shaders._due[shader].keep
		if keep is Shader:
			if keep.resource_path.begins_with("res://") and not keep.resource_path.contains("::"):
				shaders[keep.resource_path] = true
			continue
		var fresh: BaseMaterial3D = ORMMaterial3D.new() if keep is ORMMaterial3D else StandardMaterial3D.new()
		var settings := {}
		if keep is ORMMaterial3D:
			settings.orm = true
		for property: Dictionary in fresh.get_property_list():
			if property.usage & PROPERTY_USAGE_STORAGE and property.type in [TYPE_BOOL, TYPE_INT] \
					and property.name not in ["render_priority", "resource_local_to_scene"] and keep.get(property.name) != fresh.get(property.name):
				settings[property.name] = keep.get(property.name)
		materials[JSON.stringify(settings, "", true)] = settings


func _write(shaders: Dictionary, materials: Dictionary) -> void:
	var paths := shaders.keys()
	paths.sort()
	var keys := materials.keys()
	keys.sort()
	var file := FileAccess.open(_record, FileAccess.WRITE)
	file.store_string(JSON.stringify({shaders = paths, materials = keys.map(func(key: String) -> Dictionary: return materials[key])}, "\t", true) + "\n")
	file.close()
