## VQ-RTL-L3b. Freeze production geometry and vary only cone width, rays and sample pattern.
extends "capture_rt_film.gd"

const Controller := preload("res://render/ray_tracing/controller.gd")
const Extra := preload("res://aircraft/extra_300s_model.gd")
const Truck := preload("res://vehicles/ground/mt8_model.gd")
const REGION := Rect2i(640, 220, 640, 640)
var _tracer: Controller


func _run() -> void:
	if _out.is_empty() or FileAccess.file_exists(_out) or DirAccess.make_dir_recursive_absolute(_out.get_base_dir()) != OK:
		quit(2)
		return
	if not HighGraphics.active() or root.size != Vector2i(1920, 1080) or not RenderingServer.has_method(&"openrc_rt_get_status"):
		quit(2)
		return
	_report.step = "VQ-RTL-L3b"
	_report.adapter = RenderingServer.get_video_adapter_name()
	_report.region = str(REGION)
	ShaderClock.register()
	ShaderClock.update(0.0, Vector3.ZERO)
	root.msaa_3d = Viewport.MSAA_4X
	root.add_child(_world)
	root.add_child(_camera)
	_camera.current = true
	_camera.fov = 24
	_camera.near = 0.01
	if not Atmosphere.configure_appearance(SkyConfig.for_preset("clear")):
		quit(2)
		return
	Atmosphere.engine_shadows = true
	_light(25.0)
	_report.transitions = []
	_report.audit = "--audit" in OS.get_cmdline_user_args()
	var originals := {}
	for turn in 21:
		var subject: String = ["wheel", "canopy", "film"][turn % 3]
		var visual: Dictionary
		match subject:
			"wheel": visual = Truck.build()
			"film": visual = Stik.build()
			"canopy": visual = Extra.build()
		if not visual.has("root"):
			printerr(visual.get("error", "Missing geometry"))
			quit(2)
			return
		root.add_child(visual.root)
		_frame(subject, visual)
		if not await _start(visual):
			quit(2)
			return
		if turn < 3:
			for cutoff in [25, 30, 40]:
				for rays in [1, 2, 4]:
					for seed in [0, 7, 19]:
						await _sample(cutoff, rays, seed, "%s_%d_%d_%d" % [subject, cutoff, rays, seed])
			originals[subject] = _report.captures.get(subject + "_25_1_0")
		var label := "return_%02d" % turn
		await _sample(25, 1, 0, label)
		if _report.captures.get(label) != originals[subject]:
			_report.errors.append(label + " opening state changed")
		var status := _tracer.describe()
		var started := Time.get_ticks_usec()
		_tracer.retire()
		var retire_us := Time.get_ticks_usec() - started
		var ended := _tracer.describe()
		var audit: Dictionary = ended.get("world_audit", {})
		if _report.audit and (audit.is_empty() or audit.errors != 0 or audit.active or audit.starts != 1 \
				or audit.comparisons <= 0 or audit.native != turn + 1 or audit.claim != turn + 1):
			_report.errors.append(label + " incorrect generation or retirement")
		if ended.engine_status.engine_scene or ended.engine_status.enabled or ended.engine_status.debug_flags != 0:
			_report.errors.append(label + " still tracing")
		_report.transitions.append({"subject": subject, "world": status.engine_status.rt_world_generation,
			"audit": audit, "retire_us": retire_us, "live_draws": status.frames_submitted})
		_tracer.free()
		visual.root.free()
		await RenderingServer.frame_post_draw
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(_report, "  ") + "\n")
	file.close()
	print("L3b ", _report.captures.size(), " captures ", _report.errors)
	quit(0 if _report.errors.is_empty() else 1)


func _frame(subject: String, visual: Dictionary) -> void:
	if subject == "film":
		_camera.look_at_from_position(Vector3(0.25, 1.35, 1.85), Vector3.ZERO, Vector3.UP)
		return
	if subject == "canopy":
		var canopy := visual.root.find_child("canopy", true, false) as MeshInstance3D
		var aim := canopy.global_transform * canopy.get_aabb().get_center()
		_camera.look_at_from_position(aim + Vector3(-1.3, 0.6, 0.6), aim, Vector3.UP)
		return
	var wheel := visual.nodes.FL_WheelMesh as MeshInstance3D
	var center := wheel.global_transform * wheel.get_aabb().get_center()
	var eye := center + Vector3(signf(center.x) * 0.55, 0.09, -0.16)
	_camera.look_at_from_position(eye, center, Vector3.UP)
	_report.center = str(center)
	_report.eye = str(eye)
	_report.materials = {}
	for i in wheel.mesh.get_surface_count():
		var material := wheel.get_active_material(i) as StandardMaterial3D
		if material != null:
			_report.materials[material.resource_name] = [material.roughness, material.metallic, material.roughness_texture != null]


func _start(visual: Dictionary) -> bool:
	_tracer = Controller.new()
	root.add_child(_tracer)
	_tracer.caster_scene = "engine"
	_tracer.requested_debug_flags = 200
	_tracer.specular_samples = 1
	_tracer.audit_gates = _report.audit
	if not _tracer.configure(visual, _camera, _sun, _world.environment, 1):
		printerr(_tracer.reason)
		return false
	for i in 240:
		await RenderingServer.frame_post_draw
		if i >= 48 and _tracer.state == Controller.State.ACTIVE and not _tracer.engine_builds_pending():
			return true
	printerr("Unsettled scene ", _tracer.reason)
	return false


func _sample(cutoff: int, rays: int, seed: int, label: String) -> void:
	_tracer.specular_max_roughness = float(cutoff) / 100.0
	_tracer.specular_samples = rays
	_tracer.capture_sample = seed
	for frame in 6:
		await RenderingServer.frame_post_draw
	var status: Dictionary = _tracer.describe().engine_status
	if status.debug_flags != 200 or not status.active or status.lit_instances <= 0 or status.specular_samples != rays \
			or not is_equal_approx(status.specular_max_roughness, _tracer.specular_max_roughness):
		_report.errors.append(label + " inactive or wrong settings")
	var path := _out.get_base_dir().path_join(label + ".png")
	if root.get_texture().get_image().get_region(REGION).save_png(path) != OK:
		_report.errors.append(label + " missing frame")
	_report.captures[label] = {"sha256": FileAccess.get_sha256(path), "lit": status.lit_instances,
		"tlas": status.tlas_instances, "rays": rays, "cutoff": cutoff, "seed": seed}
