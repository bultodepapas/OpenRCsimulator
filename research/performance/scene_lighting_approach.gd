extends SceneTree
## Offline prescribed approach. Field and aircraft are production presentation owners.
## The output contains no HUD, case label or settings overlay.

const World := preload("res://render/world/world.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Airplane := preload("res://render/airplane.gd")
const Magnifier := preload("res://render/camera/magnifier.gd")
const Shadow := preload("res://render/shadow.gd")
const Pilot := preload("res://render/pilot_camera.gd")
const Rig := preload("res://render/lighting/aircraft_lighting_rig_3d.gd")
const Profile := preload("res://render/lighting/lighting_profile.gd")
const Preferences := preload("res://render/lighting/lighting_policy.gd")
const Policy := preload("res://render/lighting/scene_light_policy.gd")
const Evidence := preload("res://render/visual_evidence.gd")
const SIZE := Vector2i(2560, 1600)
const FPS := 24
const FRAME_COUNT := 97

func _initialize() -> void:
	_capture.call_deferred()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	var output := OS.get_environment("PILOT_OUTPUT")
	var end := OS.get_environment("PILOT_END")
	var hour := OS.get_environment("PILOT_HOUR")
	if end not in ["east", "west"] or hour not in ["blue_hour", "night_dark"] or DirAccess.dir_exists_absolute(output):
		_fail("A new output directory and a supported end and hour are required")
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		_fail("Cannot create output directory")
		return
	seed(414516)
	var with_aids := OS.get_environment("PILOT_AIDS") == "reduced_inset"
	var settings := {"aircraft_lighting_reduced_flashes": with_aids, "aircraft_lighting_quality": "high", "aircraft_lighting_quality_source": "explicit", "scene_lights": "auto"}
	Preferences.apply(settings)
	Policy.apply(settings)
	var view := SubViewport.new()
	view.size = SIZE
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(view)
	var scene := Node3D.new()
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	view.add_child(scene)
	var f := FieldLoader.load_from()
	if not f.ok:
		_fail("Club data failed validation")
		return
	var runway: Dictionary = {}
	for surface: Dictionary in f.field.surfaces:
		if surface.id == f.field.runway: runway = surface
	var conditions := World.Conditions.resolve(PackedStringArray(["--time_of_day=" + hour, "--time_scale=0"]))
	var built := World.build(scene, f.field, Callable(), conditions, {}, {"field_lighting": "club", "field_activation": "on", "campfire": false})
	var camera := Pilot.create(scene, f.field.pilot)
	var plane_data := Airplane.build(Airplane.STIK_ID)
	if plane_data.is_empty():
		_fail("Stik model failed validation")
		return
	var plane: Node3D = plane_data.root
	scene.add_child(plane)
	var span := Shadow.model_extent(plane).x
	var inset: Magnifier
	if with_aids:
		inset = Magnifier.new()
		scene.add_child(inset)
		inset.mode = "on"
	var rig := Rig.new()
	scene.add_child(rig)
	var profile := Profile.defaults()
	profile.version = 2
	profile["installation"] = "fitted"
	var configured := rig.configure(plane, profile)
	if not configured.ok or rig.get_kit() == null or not rig.get_kit().has_node("landing_light"):
		_fail("Fitted Stik landing light unavailable: " + str(configured) + "; kit: " + str(rig.get_kit().get_children() if rig.get_kit() != null else []))
		return
	rig.set_mode("all")
	if with_aids:
		for luminous: VisualInstance3D in rig.luminous_nodes(): luminous.layers |= Magnifier.LAYER
	var shelters := scene.find_children("WorkLight*", "SpotLight3D", true, false)
	var hedges := scene.find_children("ImportedHedge*", "Node3D", true, false)
	if shelters.size() != 4 or hedges.is_empty():
		_fail("Full Club shelters or hedge missing")
		return
	var dir := 1.0 if end == "east" else -1.0
	var threshold := float(runway.center_east) + dir * 0.5 * float(runway.length_east_west)
	var marker := {"end": end, "hour": hour, "level": Policy.level, "args": Array(args), "frames": [], "fps": FPS,
		"width": SIZE.x, "height": SIZE.y, "render_method": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(), "engine": Engine.get_version_info().string,
		"shelter_work_spots": shelters.size(), "hedge_nodes": hedges.size(), "fitted": true, "mode": "all",
		"reduced_flashes": Preferences.reduced_flashes, "magnifier_requested": with_aids, "pilot_fov_deg": camera.fov, "pilot_position": [camera.position.x, camera.position.y, camera.position.z]}
	RenderingServer.render_loop_enabled = false
	# Allow the eye to adapt for two seconds at the initial pose using the same fixed clock.
	for index in range(-2 * FPS, FRAME_COUNT):
		var t := maxf(0.0, float(index) / FPS)
		var clock_s := 4.0 + float(index) / FPS
		var from_threshold := 40.0 - 12.0 * t
		plane.position = Vector3(threshold + dir * from_threshold, 1.15 + from_threshold * tan(deg_to_rad(4.0)), -float(runway.center_north))
		plane.rotation = Vector3(0.0, dir * PI / 2.0, 0.0)
		camera.look_at(plane.position)
		if with_aids: inset.update(camera, plane.position, span, plane, true)
		if index == 32 or index == 64:
			World.set_night_options("club", false, "off" if index == 32 else "on")
		World.update(built.environment, clock_s, Vector3.ZERO, plane.position, camera)
		rig.advance(clock_s, {"distance_m": plane.position.distance_to(camera.position), "exposure": World.Exposure.last, "effects_allowed": true})
		if index < 0 and index != -1: continue
		await process_frame
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		RenderingServer.force_draw(false, 1.0 / FPS)
		if index < 0: continue
		var img := view.get_texture().get_image()
		var file := output.path_join("%03d.png" % index)
		if img == null or img.get_size() != SIZE or img.save_png(file) != OK:
			_fail("Frame write failed at %d" % index)
			return
		var row := {"frame": index, "clock": clock_s, "from_threshold_m": from_threshold, "exposure": World.Exposure.last,
			"file_sha256": FileAccess.get_sha256(file), "position_render": [plane.position.x, plane.position.y, plane.position.z]}
		if index in [0, 32, 64, 96]:
			row.scene_lights = Evidence.scene_lights(scene)
			if with_aids:
				var inset_view := inset.camera.get_viewport() as SubViewport
				var inset_image := inset_view.get_texture().get_image()
				if not inset.shown or inset_view == null or not inset.camera.current \
						or inset.camera.get_world_3d() != camera.get_world_3d() or inset_image == null or inset_image.is_empty():
					_fail("Magnifier could not draw the shared aircraft world")
					return
				row.inset = {"shown": inset.shown, "pixels": [inset_image.get_width(), inset_image.get_height()],
					"cull_mask": inset.camera.cull_mask, "position": [inset.camera.position.x, inset.camera.position.y, inset.camera.position.z]}
		marker.frames.append(row)
	var manifest := FileAccess.open(output.path_join("receipt.json"), FileAccess.WRITE)
	manifest.store_string(JSON.stringify(marker))
	manifest.close()
	rig.dispose()
	view.free()
	print("PILOT_CAPTURE_OK ", end, " ", hour, " level ", Policy.level, " frames ", FRAME_COUNT)
	quit()
