## UI-25-R3. Projection and handoff checks use deterministic travel, independent of wall time.
extends SceneTree

const Orbit := preload("res://ui/home_showcase.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Preferences := preload("res://app_state/preferences.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const PREFS := "user://test_home_showcase.cfg"

class Shell extends "res://app_root.gd":
	var focused := true
	func _dynamic_resolution_window_ready() -> bool:
		return focused

var failures := 0
var checks := 0


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	run.call_deferred()


func fits(camera: Camera3D, model: Transform3D, bounds: AABB, area: Rect2) -> bool:
	var viewport := camera.get_viewport().get_visible_rect().size
	for i in 8:
		var point := model * bounds.get_endpoint(i)
		if camera.is_position_behind(point) or not area.has_point(camera.unproject_position(point) / viewport):
			return false
	return camera.position.y > camera.near and absf(camera.basis.x.y) < 0.00001


func projection() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = Orbit.FOV
	camera.near = 0.03
	for size in [Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(720, 1280)]:
		var orbit := Orbit.new()
		if size.x >= size.y:
			orbit.set_runway({center_north=15.0, center_east=0.0, length_east_west=100.0, width_north_south=12.0}, 0.0)
		root.size = size
		await process_frame
		for extent: Vector3 in [Vector3(1.6, 0.45, 1.2), Vector3(0.25, 0.08, 0.25), Vector3(1.2, 1.5, 5.0)]:
			var bounds := AABB(-extent * 0.5, extent)
			var model := Transform3D(Basis(Vector3.UP, 1.4), Vector3(7, extent.y / 2.0, -15))
			orbit.bind(model, bounds, "club_field", 32.0, 0.6)
			for area in [Rect2(0.36, 0.15, 0.59, 0.7), Rect2(0.78, 0.16, 0.17, 0.69)]:
				var opening := Transform3D.IDENTITY
				var clear := true
				for i in 513:
					orbit.seek(i * 0.25)
					clear = orbit.pose(camera, root.get_visible_rect().size, area) and clear
					if size.x >= size.y:
						clear = clear and absf(camera.position.x) < 49.75 and absf(camera.position.z + 15.0) < 5.75
					if i == 0: opening = camera.transform
					clear = clear and fits(camera, model, bounds, area)
				check(clear, "all projected corners inside %s at %s with %s" % [area, size, extent])
				check(opening.is_equal_approx(camera.transform), "seam returns to the opening")
	root.size = Vector2i(1920, 1080)
	await process_frame
	for site: String in ["green_paradise", "kyoto_pontocho"]:
		var orbit := Orbit.new()
		var kyoto := site == "kyoto_pontocho"
		var start := 204.0 if kyoto else 32.0
		var sweep := 20.0 if kyoto else -65.0
		var center := Vector3(-12, 0, -13) if kyoto else Vector3(0, 0, -15)
		orbit.set_runway({center_north=-center.z, center_east=center.x,
			length_east_west=140.0 if kyoto else 100.0, width_north_south=14.0 if kyoto else 12.0}, 0.0)
		var model := Transform3D(Basis.IDENTITY, center + Vector3(7, 0.25, 0))
		var box := AABB(Vector3(-0.8, -0.2, -0.6), Vector3(1.6, 0.4, 1.2))
		var area := Rect2(0.36, 0.15, 0.59, 0.7)
		orbit.bind(model, box, site, start, 1.5)
		for i in [0, 1, 3, 4]:
			orbit.seek(32.0 * i)
			var expected := deg_to_rad(start + sweep * sin(i * PI * 0.5))
			check(orbit.pose(camera, root.get_visible_rect().size, area) and fits(camera, model, box, area)
				and absf(angle_difference(atan2(camera.basis.z.x, -camera.basis.z.z), expected)) < 0.001,
				"%s framed at quarter %s" % [site, i])
	camera.free()


func run() -> void:
	await projection()
	var driver := Driver.new(self)
	root.size = Vector2i(1920, 1080)
	var prefs: Dictionary = Preferences.DEFAULTS.duplicate(true)
	prefs.first_flight_hint_seen = true
	prefs.check_updates = false
	check(Preferences.save_to(PREFS, prefs) == OK, "isolated profile")
	var app := Shell.new()
	app.preferences_path = PREFS
	app.user_args = PackedStringArray()
	app.home_flight_prefetch_mode = "off"
	app.home_preview_lookahead = false
	root.add_child(app)
	await driver.settle()
	var scene: Node3D = app.home_scene
	var orbit := Orbit.new()
	scene.showcase = orbit
	scene._frame_aircraft()
	check(scene.camera.get_meta(&"openrc_optics") == "lens", "Home uses lens optics")
	var no_damage := true
	for item: Node in scene.get_node("Field").find_children("cell_*", "MeshInstance3D", true, false):
		no_damage = no_damage and not item.has_meta("damage_pristine_mesh")
	check(no_damage, "no destructible cell copies")
	var parked: Transform3D = scene.airplane.root.transform
	for i in 60: app._tick_home_showcase(1.0 / 60.0)
	check(not orbit.moving and orbit.phase == 0.0, "opening dwell")
	for i in 180: app._tick_home_showcase(1.0 / 60.0)
	check(orbit.moving and orbit.phase > 1.0 and scene.airplane.root.transform == parked, "only camera moves")
	var stopped := orbit.phase
	app.focused = false
	app._tick_home_showcase(60.0)
	app.focused = true
	app._tick_home_showcase(10.0)
	check(orbit.phase == stopped and not orbit.moving, "focus restore discards hidden time")
	for flag in ["reduced", "static", "covered", "hangar"]:
		UiTheme.reduced_motion = flag == "reduced"
		app._last_presentation.home_camera_motion = flag != "static"
		if flag == "covered": app.open_help()
		if flag == "hangar": app.home._select_page(1)
		for i in 100: app._tick_home_showcase(0.04)
		check(orbit.phase == stopped and not orbit.moving, "hold " + flag)
		if flag == "covered": app.close_help()
		if flag == "hangar": app.home._select_page(0)
	var paint: String = app.home.livery_id
	app.open_livery_picker()
	await driver.settle()
	var gallery: Node = app.screens.top()
	check(app.screens.is_top("liveries"), "opened skin gallery")
	if app.screens.is_top("liveries"):
		gallery._inspect.pressed.emit()
		for i in 80: app._tick_home_showcase(0.04)
		check(orbit.phase == 16.0 and app.home.livery_id == paint, "inspection holds angle without changing skin")
		check(fits(scene.camera, parked, scene._presentation.bounds, gallery.showcase_area()), "fits beside skin gallery")
		app.close_livery_picker()
	orbit.seek(55.0)
	app._tick_home_showcase(0.01)
	var forward: Vector3 = -scene.camera.basis.z
	check(absf(rad_to_deg(atan2(forward.x, -forward.z)) - 51.16) < 0.1, "lake bearing")
	check(fits(scene.camera, parked, scene._presentation.bounds, app.home.showcase_area()), "Stik fits beside controls")
	await driver.close_app(app)
	for suffix in ["", ".display", ".controllers", ".legacy_rc"]:
		var path := ProjectSettings.globalize_path(PREFS + suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	print("Home showcase: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
