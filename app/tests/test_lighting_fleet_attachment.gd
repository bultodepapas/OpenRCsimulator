extends SceneTree
## Exercise every fixed-wing visual family through the actual catalog and builder.

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Airplane := preload("res://render/airplane.gd")
const Lights := preload("res://render/world/aircraft_lights.gd")
const Rig := preload("res://render/lighting/aircraft_lighting_rig_3d.gd")
const Profile := preload("res://render/lighting/lighting_profile.gd")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
const Exposure := preload("res://render/world/exposure.gd")
const Clock := preload("res://render/shader_clock.gd")
const ViewportColor := preload("res://render/viewport_color.gd")
const STRIPS := ["strip_left", "strip_right", "strip_top_left", "strip_top_right"]
const BULBS := ["nav_left", "nav_right", "nav_tail", "strobe_left", "strobe_right", "landing_lamp"]
const CAPTURE_SIZE := Vector2i(1920, 1080)
const CAPTURE_EXPOSURE := 8.0
const CAPTURE_TICK := 1980

var _checks := 0
var _failures := 0
var _built := 0
var _physical_nodes := 0
var _vertices := 0
var _capture_requested := false
var _capture_directory := ""
var _capture_viewport: SubViewport
var _capture_camera: Camera3D
var _capture_records: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check("uniform millimetre mounts remain usable", Lights._invertible_mount(Basis.from_scale(Vector3.ONE * 0.001)))
	_check("collapsed mounts are rejected", not Lights._invertible_mount(Basis.from_scale(Vector3(1e-8, 1, 1))))
	_check("nearly parallel mount axes are rejected",
		not Lights._invertible_mount(Basis(Vector3.RIGHT, Vector3(1, 1e-8, 0), Vector3.BACK)))
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-physical-led-fleet="):
			_capture_requested = true
			_capture_directory = argument.trim_prefix("--capture-physical-led-fleet=").strip_edges()
	if _capture_requested and not _prepare_capture():
		quit(1)
		return
	var families: PackedStringArray = Catalog.airplane_visual_families()
	_check("catalog exposes fixed-wing visual families", not families.is_empty())
	for family: String in families:
		var id := _representative(family)
		_check("%s has a non-rotorcraft catalog entry" % family, not id.is_empty())
		if id.is_empty():
			continue
		var airplane: Dictionary = Airplane.build(id)
		_check("%s builds its actual aircraft" % family, not airplane.is_empty() and airplane.get("root") is Node3D)
		if airplane.is_empty() or not airplane.get("root") is Node3D:
			continue
		var model := airplane.root as Node3D
		if _capture_viewport != null:
			_capture_viewport.add_child(model)
		else:
			root.add_child(model)
		var kit := Lights.attach(model)
		_built += 1
		_check("%s installs one NightKit" % family, kit != null and kit == Lights.attach(model))
		if kit == null:
			model.free()
			continue
		if _capture_viewport != null:
			await _capture_family(family, id, model, kit)
		var supports: Array = kit.get_meta("supported_light_groups", [])
		_check("%s supports the installed orientation strips" % family, supports.has("orientation"))
		for name: String in STRIPS:
			var strip := kit.get_node_or_null(name) as MeshInstance3D
			_check("%s %s has physical geometry and a finite fitted path" % [family, name],
				_physical(strip) and _path_is_finite(strip))
			if strip != null:
				_check("%s %s follows its mounting host" % [family, name], _follows_host(model, kit, strip))
		for name: String in BULBS:
			var bulb := kit.get_node_or_null(name) as MeshInstance3D
			_check("%s %s has physical bulb geometry" % [family, name], _physical(bulb))
			if bulb != null:
				var anchors: Dictionary = model.get_meta("light_anchors", {})
				var anchor: Variant = anchors.get(name, {})
				if anchor is Dictionary and not bool(anchor.get("enabled", true)):
					_check("%s %s preserves its disabled factory fitting" % [family, name], not bulb.visible)
				else:
					_check("%s %s follows its mounting host" % [family, name], _follows_host(model, kit, bulb))
		Lights.set_mode(kit, "all")
		var all_strips_visible := true
		for name: String in STRIPS:
			var strip := kit.get_node_or_null(name) as Node3D
			all_strips_visible = all_strips_visible and strip != null and strip.visible
		Lights.set_mode(kit, "nav")
		var nav_hides_strips := true
		for name: String in STRIPS:
			var strip := kit.get_node_or_null(name) as Node3D
			nav_hides_strips = nav_hides_strips and strip != null and not strip.visible
		Lights.set_mode(kit, "off")
		_check("%s ALL, NAV and OFF control the physical strips" % family,
			all_strips_visible and nav_hides_strips and not kit.visible)
		var fit_warnings: PackedStringArray = kit.get_meta("layout_warnings", PackedStringArray())
		_check("%s has no unresolved automatic fitting diagnostics" % family, fit_warnings.is_empty())
		var removable := Lights.attach(model, {}, "fitted")
		var anchors: Dictionary = model.get_meta("light_anchors", {})
		var supported: Array = removable.get_meta("supported_light_groups", [])
		for role: String in ["nav_left", "nav_right"]:
			var lens := removable.get_node_or_null(NodePath(role)) as MeshInstance3D
			if supported.has("navigation") and anchors.get(role, {}).get("enabled", true):
				_check("%s fits the %s optic on an actual mount" % [family, role], lens != null and lens.has_meta("follow"))
		var landing := removable.get_node_or_null("landing_light") as SpotLight3D
		if family in [Airplane.STIK_ID, Airplane.EXTRA_ID]:
			_check(family + " has its removable landing socket", landing != null)
		if landing != null and not anchors.has("landing"):
			var lens := removable.get_node("landing_lamp") as MeshInstance3D
			var apex := lens.position + lens.basis.y * float(lens.get_meta("lamp_aperture_offset_m"))
			var axis := Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(-6.0))
			_check(family + " aims through the physical lens toward approach",
				-landing.basis.z.normalized().dot(axis) > 0.9999 and apex.distance_to(landing.position) < 0.00001
				and lens.basis.y.normalized().dot(axis) > 0.9999 and lens.get_meta("follow") == landing.get_meta("follow"))
			if family in [Airplane.STIK_ID, Airplane.EXTRA_ID]:
				_check(family + " supports all ten landing socket feet on the owning skin", _landing_socket_touches(model, lens))
		print("Fleet %s (%s): %s" % [family, id, str(removable.get_meta("layout_warnings", []))])
		model.free()
		await process_frame
	_check("fleet covers every current fixed-wing family", _built == families.size())
	if _capture_viewport != null:
		_check("capture records three views per built family", _capture_records.size() == _built * 3)
		_write_capture_manifest(families)
		_capture_viewport.free()
	print("Fleet attachment: %d families, %d physical nodes, %d mesh vertices, %d checks, %d failed" % [
		_built, _physical_nodes, _vertices, _checks, _failures])
	quit(1 if _failures else 0)


func _prepare_capture() -> bool:
	if not _capture_directory.is_absolute_path() or DisplayServer.get_name() == "headless":
		_check("capture requires an absolute directory and a native display", false)
		return false
	var error := DirAccess.make_dir_recursive_absolute(_capture_directory)
	if error != OK:
		_check("capture directory can be created", false)
		return false
	LightingPolicy.apply({"aircraft_lighting_quality": "high", "aircraft_lighting_show_vfx": true})
	Exposure.set_value(CAPTURE_EXPOSURE)
	Clock.register()
	Clock.update(float(CAPTURE_TICK) / 240.0)
	_capture_viewport = SubViewport.new()
	_capture_viewport.size = CAPTURE_SIZE
	_capture_viewport.own_world_3d = true
	_capture_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	ViewportColor.configure(_capture_viewport)
	root.add_child(_capture_viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.012, 0.018, 0.035)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.035
	environment.tonemap_exposure = CAPTURE_EXPOSURE
	var world := WorldEnvironment.new()
	world.environment = environment
	_capture_viewport.add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, -28, 0)
	key.light_energy = 0.08
	key.shadow_enabled = false
	_capture_viewport.add_child(key)
	_capture_camera = Camera3D.new()
	_capture_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_capture_camera.near = 0.001
	_capture_camera.far = 1000.0
	_capture_viewport.add_child(_capture_camera)
	_capture_camera.current = true
	_check("capture uses a 1920x1080 isolated viewport", _capture_viewport.size == CAPTURE_SIZE)
	return true


func _capture_family(family: String, id: String, model: Node3D, kit: Node3D) -> void:
	var profile: Dictionary = Profile.preset("neon_rgb")
	profile["selection"] = "custom"
	profile["brightness"] = 1.0
	for zone: Dictionary in profile.get("zones", []):
		if str(zone.get("id", "")).begins_with("strip_"):
			zone["enabled"] = true
			zone["brightness"] = 1.0
			zone.pattern.id = "steady"
			zone.pattern.palette = ["#148CFF"]
	var rig := Rig.new()
	_capture_viewport.add_child(rig)
	var configured: Dictionary = rig.configure(model, profile)
	_check("%s capture configures its real blue lighting rig" % family, bool(configured.get("ok", false)))
	if not bool(configured.get("ok", false)):
		rig.free()
		return
	Lights.update_dynamic(kit, model, 1.0)
	rig.set_mode("all", 1.0)
	var telemetry := {"exposure": CAPTURE_EXPOSURE, "distance_m": 0.0, "effects_allowed": false}
	var seconds := float(CAPTURE_TICK) / 240.0
	rig.advance(seconds, telemetry)
	rig.advance(seconds, telemetry)
	var spill_count := 0
	for child: Node in kit.find_children("strip_spill_*", "OmniLight3D", true, false):
		var light := child as OmniLight3D
		if light != null and str(light.name).begins_with("strip_spill_") and light.visible and light.light_energy > 0.0:
			spill_count += 1
	_check("%s capture has active budgeted surface spill" % family, spill_count > 0)
	var bounds: AABB = Lights.bounds(model, true).all
	var center := model.to_global(bounds.get_center())
	var distance := maxf(bounds.size.length() * 2.5, 2.0)
	var full_size := maxf(maxf(bounds.size.x * 0.85, bounds.size.z * 0.85), 0.4)
	for view: String in ["upper", "lower"]:
		var sign_value := 1.0 if view == "upper" else -1.0
		_capture_camera.size = full_size
		_capture_camera.look_at_from_position(center + Vector3(0.25, sign_value, 0.65).normalized() * distance, center, Vector3.UP)
		await _capture_view(family, id, view, center, spill_count)
	var strip := kit.get_node_or_null("strip_top_left") as MeshInstance3D
	var bulb := kit.get_node_or_null("nav_left") as Node3D
	var path: PackedVector3Array = strip.get_meta("lighting_centerline", PackedVector3Array()) if strip != null else PackedVector3Array()
	_check("%s close capture has a strip and wingtip bulb" % family, strip != null and bulb != null and not path.is_empty())
	if strip != null and bulb != null and not path.is_empty():
		var strip_tip := strip.to_global(path[-1])
		var lamp_position := bulb.global_position
		var target := (strip_tip + lamp_position) * 0.5
		var detail_size := maxf(0.10, strip_tip.distance_to(lamp_position) * 2.0)
		_capture_camera.size = detail_size
		_capture_camera.look_at_from_position(target + Vector3(-0.45, 1.0, 0.65).normalized() * maxf(0.5, detail_size * 2.5), target, Vector3.UP)
		await _capture_view(family, id, "detail", target, spill_count)
	rig.dispose()
	rig.free()


func _capture_view(family: String, id: String, view: String, target: Vector3, spill_count: int) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = _capture_viewport.get_texture().get_image()
	image = ViewportColor.display_image(image, _capture_viewport.use_hdr_2d)
	var filename := "%s__%s.png" % [id, view]
	var saved := image != null and image.get_size() == CAPTURE_SIZE and image.save_png(_capture_directory.path_join(filename)) == OK
	_check("%s %s capture writes a 1920x1080 frame" % [family, view], saved)
	_capture_records.append({"family": family, "aircraft_id": id, "view": view, "file": filename, "saved": saved,
		"camera_position_m": _vector_array(_capture_camera.global_position), "target_m": _vector_array(target),
		"orthographic_height_m": _capture_camera.size, "active_spill_lights": spill_count})


func _write_capture_manifest(families: PackedStringArray) -> void:
	var output := {"format": "openrc-physical-led-fleet-capture v1", "families": Array(families),
		"dimensions": {"width": CAPTURE_SIZE.x, "height": CAPTURE_SIZE.y},
		"renderer": {"method": RenderingServer.get_current_rendering_method(),
			"driver": RenderingServer.get_current_rendering_driver_name(), "adapter": RenderingServer.get_video_adapter_name(),
			"api": RenderingServer.get_video_adapter_api_version(), "engine": Engine.get_version_info()},
		"lighting": {"profile": "custom steady blue", "strip_color": "#148CFF", "exposure": CAPTURE_EXPOSURE,
			"ambient_energy": 0.035, "key_energy": 0.08, "tick": CAPTURE_TICK, "frequency_hz": 240},
		"captures": _capture_records}
	var file := FileAccess.open(_capture_directory.path_join("manifest.json"), FileAccess.WRITE)
	if file == null:
		_check("capture manifest opens for writing", false)
		return
	file.store_string(JSON.stringify(output, "  ", true, true) + "\n")
	file.close()
	_check("capture manifest is written", FileAccess.file_exists(_capture_directory.path_join("manifest.json")))


func _vector_array(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


func _representative(family: String) -> String:
	for id: String in Catalog.ids():
		if not Catalog.is_rotorcraft(id) and Catalog.visual_family(id) == family:
			return id
	return ""


func _physical(node: MeshInstance3D) -> bool:
	if node == null or node.mesh == null or node.mesh.get_surface_count() < 2 \
			or not bool(node.get_meta("lighting_physical", false)):
		return false
	var arrays: Array = node.mesh.surface_get_arrays(0)
	var package: Array = node.mesh.surface_get_arrays(1)
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array \
			or not package[Mesh.ARRAY_VERTEX] is PackedVector3Array \
			or not node.mesh.surface_get_material(1) is StandardMaterial3D:
		return false
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	if tags.size() != vertices.size() or (package[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() < 3:
		return false
	var halo := false
	var body := false
	for tag: Vector2 in tags:
		if tag.y < 0.5:
			return false
		halo = halo or tag.x < 0.5
		body = body or tag.x > 0.5
	if halo and body:
		_physical_nodes += 1
		_vertices += vertices.size() + (package[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	return halo and body


func _path_is_finite(node: MeshInstance3D) -> bool:
	if node == null:
		return false
	var path: Variant = node.get_meta("lighting_centerline", null)
	if not path is PackedVector3Array or (path as PackedVector3Array).size() < 2:
		return false
	for point: Vector3 in path:
		if not point.is_finite():
			return false
	return int(node.get_meta("lighting_led_count", 0)) >= 2


func _landing_socket_touches(model: Node3D, lens: MeshInstance3D) -> bool:
	var host := model.get_node(lens.get_meta("follow")) as MeshInstance3D
	var shell := (lens.get_meta("passive_shell") as WeakRef).get_ref() as MeshInstance3D
	if host == null or shell == null or shell.mesh.get_surface_count() != 3: return false
	var bvh := Lights._surface_bvh(host.mesh.get_faces())
	var shell_to_host := host.global_transform.affine_inverse() * shell.global_transform
	var normal: Vector3 = lens.get_meta("lighting_mount_normal")
	var world_normal := (model.global_basis.inverse().transposed() * normal).normalized()
	var probe := host.global_basis.inverse() * world_normal * 0.00055
	var vertices: PackedVector3Array = shell.mesh.surface_get_arrays(2)[Mesh.ARRAY_VERTEX]
	if bvh == null or vertices.size() != 40: return false
	for index in range(0, vertices.size(), 4):
		var foot := shell_to_host * vertices[index]
		if bvh.intersect_segment((foot + probe) * Lights.SURFACE_QUERY_SCALE, (foot - probe) * Lights.SURFACE_QUERY_SCALE).is_empty():
			return false
	return true


func _follows_host(model: Node3D, kit: Node3D, node: Node3D) -> bool:
	if not node.has_meta("follow") or not bool(node.get_meta("follow_transform", false)):
		return false
	var host := model.get_node_or_null(node.get_meta("follow")) as Node3D
	if host == null or (host != model and not model.is_ancestor_of(host)):
		return false
	var original := host.transform
	var host_before := Lights._root_local(host, model)
	if not host_before.is_finite() or not Lights._invertible_mount(host_before.basis):
		return false
	var relative := host_before.affine_inverse() * node.transform
	var previous_global := node.global_transform
	host.position += Vector3(0.003, 0.002, -0.001)
	host.rotate_y(0.07)
	Lights.update_dynamic(kit, model, 1.0)
	var expected := Lights._root_local(host, model) * relative
	var matches := node.transform.is_equal_approx(expected) and not node.global_transform.is_equal_approx(previous_global)
	host.transform = original
	Lights.update_dynamic(kit, model, 1.0)
	return matches


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL ", label)
