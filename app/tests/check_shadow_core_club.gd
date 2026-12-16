## Rendered Club smoke check. Run with -- --require-native to require the
## C++ fitter. --out=<directory> saves the runway and depth map for inspection.
extends SceneTree

const Flight := preload("res://main.gd")
const FlightSession := preload("res://sim/flight_session.gd")
const Settings := preload("res://render/shadow_settings.gd")
const Preferences := preload("res://app_state/display_preferences.gd")
const Screen := preload("res://ui/settings_screen.gd")
const PREFS := "user://check_shadow_core_club.cfg"
var _out := ""
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _checkpoint(_stage: String) -> bool:
	await process_frame
	return true


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed = true
		push_error(label)


func _frames() -> void:
	for frame in 5:
		await RenderingServer.frame_post_draw


func _capture(label: String) -> Image:
	await _frames()
	var image := root.get_texture().get_image()
	if not _out.is_empty():
		_check(image.save_png(_out.path_join(label + ".png")) == OK, "capture " + label)
	return image


func _select(screen: CanvasLayer, technique: String) -> void:
	var picker: OptionButton = screen.find_child("ShadowTechnique", true, false)
	var index := Settings.TECHNIQUES.find(technique)
	_check(picker.get_item_metadata(index) == technique, "menu order")
	picker.select(index)
	picker.item_selected.emit(index)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if DisplayServer.get_name() == "headless":
		printerr("Club shadow check requires a renderer")
		quit(1)
		return
	var path := ProjectSettings.globalize_path(PREFS)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	Settings.apply({})
	var flight := Flight.new()
	flight.interactive_start = true
	flight.external_controller_selection = true
	flight.accident_reports_enabled = false
	flight.landscape_id = "club_field"
	flight.aircraft_id = "jensen-das-ugly-stik-60"
	flight.start_choice = FlightSession.START_RUNWAY
	flight.trim_throttle = FlightSession.CRUISE_TRIM_THROTTLE # Match Home's stock production profile.
	flight.startup_checkpoint = _checkpoint
	root.add_child(flight)
	for frame in 2400:
		if flight.startup_complete or not flight.startup_error.is_empty():
			break
		await process_frame
	if not flight.startup_complete or not flight.startup_error.is_empty():
		push_error("Club startup failed " + flight.startup_error)
		quit(1)
		return
	var screen := Screen.new(Preferences.new(PREFS), "en")
	screen.presentation_changed.connect(func(config: Dictionary) -> void: Settings.apply(config))
	root.add_child(screen)
	await process_frame
	screen.visible = false
	var tick: int = flight.session.sim.tick
	_check(flight.process_mode == Node.PROCESS_MODE_DISABLED and flight.session.holds.has("loading"),
		"staged flight holds the camera and pose during the pixel comparison")
	await _capture("pilot")
	var focus: Vector3 = flight._airplane.root.global_position
	flight._camera.position = focus + Vector3(1.25, 1.2, 2.1)
	flight._camera.look_at(focus)
	flight._camera.fov = 45
	print("Club focus=", focus, " mode=", flight._shadow_mode)
	await _capture("automatic")
	_select(screen, "shadowcore")
	screen.keep_changes()
	_check(Preferences.new(PREFS).config.shadow_technique == "shadowcore", "saved ShadowCore")
	var projector: Node = flight._shadow.get_node("ProjectedShadow")
	var shaded := await _capture("shadowcore")
	projector.receiver.visible = false
	var unshaded := await _capture("unshaded")
	projector.receiver.visible = true
	# The red Stik and green runway are separate receivers. A solid overlay
	# or a blank depth map must fail, even if the aircraft itself is visible.
	var grass := 0
	var paint := 0
	var lit_paint := 0
	for y in range(0, shaded.get_height(), 3):
		for x in range(0, shaded.get_width(), 3):
			var base := unshaded.get_pixel(x, y)
			var delta := base.get_luminance() - shaded.get_pixel(x, y).get_luminance()
			if base.r > 0.3 and base.r > 2.0 * base.g:
				if delta > 0.04:
					paint += 1
				elif absf(delta) < 0.01:
					lit_paint += 1
			elif base.g > maxf(base.r, base.b) and delta > 0.04:
				grass += 1
	print("Club shadow samples grass=", grass, " paint=", paint, " lit paint=", lit_paint)
	_check(grass > 100 and paint > 10 and lit_paint > paint, "runway, self-shadow and lit controls")
	_check(projector.shadow_core != null and projector.receiver.visible, "Club receiver active")
	if projector.shadow_core != null:
		var native: bool = projector.shadow_core.native_fit()
		print("ShadowCore native=", native, " triangles=", projector.triangle_count, " camera=", flight._camera.position)
		_check(Settings.effective().shadow_core_fit == ("C++" if native else "GDScript"), "reported fitter")
		_check(native or not OS.get_cmdline_user_args().has("--require-native"), "missing C++ fit")
		var map: Image = projector.viewport.get_texture().get_image()
		_check(map.get_used_rect().has_area(), "nonempty depth map")
		if not _out.is_empty():
			_check(map.save_png(_out.path_join("depth.png")) == OK, "depth capture")
	_select(screen, "auto")
	await _capture("restored")
	_check(projector.shadow_core == null and projector.receiver.mesh is PlaneMesh and Settings.effective().native,
		"automatic restored the original receiver and sun")
	_check(flight.session.sim.tick == tick, "no simulation steps during held preview")
	screen._revert()
	await _frames()
	_check(projector.shadow_core != null, "revert reactivates saved technique")
	screen.free()
	flight.process_mode = Node.PROCESS_MODE_INHERIT
	flight.session.release("loading")
	flight.session.resume()
	await _frames()
	_check(flight.session.sim.tick > tick and projector.shadow_core != null, "flight advances with ShadowCore")
	await _capture("flying")
	flight.free()
	DirAccess.remove_absolute(path)
	await process_frame
	print("ShadowCore Club ", "FAIL" if _failed else "PASS")
	quit(1 if _failed else 0)
