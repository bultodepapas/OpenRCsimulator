## UI-25-R3. Projection and handoff checks use deterministic travel, independent of wall time.
extends SceneTree

const Orbit := preload("res://ui/home_showcase.gd")
const Bench := preload("res://ui/home_workbench.gd")
const CasterColor := preload("res://render/ray_tracing/caster_color.gd")
const GroundCatalog := preload("res://vehicles/ground/vehicle_catalog.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const Landscapes := preload("res://landscapes/catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Preferences := preload("res://app_state/preferences.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const Settings := preload("res://render/shadow_settings.gd")
const PREFS := "user://test_home_showcase.cfg"

class Shell extends "res://app_root.gd":
	var focused := true
	func _connect_home_preview(scene: Node3D) -> void:
		super._connect_home_preview(scene)
		scene.showcase = HomeScene.Showcase.new()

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
		var pit: Vector2 = Bench.PITS[site]
		orbit.set_pit(Bench.camera_area(site), 0.0)
		var model := Transform3D(Basis.IDENTITY, Vector3(pit.x, Bench.HEIGHT + 0.25, pit.y))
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


func pit_clearance() -> void:
	for site: String in Bench.PITS:
		var field: Dictionary = FieldLoader.load_from(Landscapes.entry(site).field_path).field
		var pit: Vector2 = Bench.PITS[site]
		for surface: Dictionary in field.surfaces:
			if surface.id == field.runway:
				var distance: float = surface.center_north + pit.y
				check(distance >= surface.width_north_south * 0.5 + 1.0, site + " pit clears the strip")
				if site == "club_field":
					check(distance >= 30 and pit.x >= 56, "Club pit row beyond the eastern fleet")


func shelf_and_frame() -> void:
	# A tapered cap and a mirrored tool must shade continuously around the
	# axis. A flat cap must still have a separate normal at the same rim.
	var kit := Bench.Kit.new()
	kit.xf.basis = Basis.from_scale(Vector3(-2, 1, 1))
	Bench._turned(kit, 0.04, 0.03, 0.02, 12, 0.0, Color.WHITE)
	var radial := Vector3(-0.5, 0.5, 0.0).normalized()
	var wall_count := 0
	var cap_count := 0
	for i in kit.verts.size():
		if kit.verts[i].is_equal_approx(Vector3(-0.06, 0.02, 0)):
			wall_count += int(kit.norms[i].is_equal_approx(radial))
			cap_count += int(kit.norms[i].is_equal_approx(Vector3.UP))
	check(wall_count == 3 and cap_count == 2, "turned parts keep smooth walls and sharp cap creases")
	var shelf := load(Bench.Shelf.PATH) as Bench.Shelf
	var count := shelf.positions.size()
	check(count > 0 and count % 3 == 0 and count <= 3 * 8000
		and count == shelf.normals.size() and count == shelf.colors.size(), "complete shelf buffers within budget")
	var bounds := AABB(shelf.positions[0], Vector3.ZERO)
	for p in shelf.positions: bounds = bounds.expand(p)
	check(absf(bounds.position.y) < 0.0001 and bounds.end.y < 0.42
		and absf(bounds.position.x) < 0.67 and bounds.end.x < 0.67
		and absf(bounds.position.z) < 0.215 and bounds.end.z < 0.215, "equipment fits the shortest shelf")
	var model := Node3D.new()
	var pose := {alignment = Basis.IDENTITY, contacts = PackedVector3Array([Vector3.ZERO]),
		bounds = AABB(Vector3(-0.7, 0, -0.6), Vector3(1.4, 0.3, 1.2))}
	var table := Bench.new("club_field")
	table.place(model, pose, Basis.IDENTITY, Vector3.ZERO)
	var first := table.mesh as ArrayMesh
	var vertices := first.surface_get_array_len(0)
	check(first.get_surface_count() == 1 and vertices <= 3 * 18000, "dressed pit table uses one surface")
	var larger := pose.duplicate()
	larger.bounds = AABB(Vector3(-1, 0, -1), Vector3(2, 0.4, 2))
	table.place(model, larger, Basis.IDENTITY, Vector3.ZERO)
	check(table.mesh != first and table.deck_size.x > 2.6, "frame follows a longer aircraft")
	table.place(model, pose, Basis.IDENTITY, Vector3.ZERO)
	check(table.mesh == first, "A/B comparisons reuse the frame and its grass")
	table.free()
	table = Bench.new("kyoto_pontocho")
	table.place(model, pose, Basis.IDENTITY, Vector3.ZERO)
	check((table.mesh as ArrayMesh).surface_get_array_len(0) < vertices, "Kyoto omits grass around the feet")
	table.free()
	model.free()


func on_bench(scene: Node3D) -> bool:
	var table := scene.get_node_or_null("PitTable") as Bench
	if table == null or not table.visible or table.mesh.get_surface_count() != 1:
		return false
	var box := table.get_aabb()
	var footprint := table.transform * box
	if footprint.position.z < 15.0 or footprint.position.x < 50.0:
		return false
	if box.size.x > table.deck_size.x + 0.001 or box.size.z > table.deck_size.y + 0.001 \
			or box.end.y > Bench.HEIGHT + 0.10:
		return false
	var contacts: PackedVector3Array = scene._presentation.contacts
	for point in contacts:
		var support := table.to_local(scene.airplane.root.to_global(point))
		if absf(support.y - Bench.HEIGHT) > 0.012 or absf(support.x) >= table.deck_size.x * 0.5 \
				or absf(support.z) >= table.deck_size.y * 0.5:
			return false
	return not contacts.is_empty()


func pit_lap(scene: Node3D, area: Rect2) -> bool:
	var orbit: Orbit = scene.showcase
	var clearing := Bench.camera_area("club_field").grow(-0.25)
	var parked: Transform3D = scene.airplane.root.transform
	for second in 129:
		orbit.seek(second)
		if not orbit.pose(scene.camera, root.get_visible_rect().size, area):
			return false
		var eye: Vector3 = scene.camera.position
		if not clearing.has_point(Vector2(eye.x, eye.z)) or not fits(scene.camera, parked, scene._presentation.bounds, area):
			return false
	return true


func select_vehicle(app: Shell, driver: Driver, id: String) -> void:
	var scene: Node3D = app.home_scene
	check(app.set_vehicle(id), id + " selected in Home")
	# Allow for a cold load of the nitro truck when capturing on a GPU.
	await driver.wait_until(func() -> bool: return scene.preview_state() != "loading", 80000)
	check(scene.preview_state() == "ready" and scene.airplane.aircraft_id == id, id + " preview committed")


func mouse(point: Vector2, down: bool, button := MOUSE_BUTTON_LEFT, double := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.double_click = double
	event.pressed = down
	if down and button == MOUSE_BUTTON_LEFT:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)


func drag(point: Vector2, delta: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point + delta
	motion.relative = delta
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)


func manual_views(app: Shell, out: String) -> void:
	var scene: Node3D = app.home_scene
	var orbit: Orbit = scene.showcase
	var camera: Camera3D = scene.camera
	var mask := camera.cull_mask
	var parked: Transform3D = scene.airplane.root.transform
	var area: Rect2 = app.home.showcase_area()
	var pixels := root.get_visible_rect().size
	var point := area.get_center() * pixels
	var initial := camera.transform
	var miss := (area.position + Vector2(0.005, 0.005)) * pixels
	mouse(miss, true)
	drag(miss, Vector2(100, 30))
	mouse(miss, false)
	app._tick_home_showcase(0)
	check(camera.transform == initial and not orbit.manual, "sky misses the parked box")
	mouse(point, true)
	app._tick_home_showcase(0)
	check(camera.transform == initial and orbit._dragging, "Home picks the aircraft without jumping")
	var half_turn := Vector2(area.size.x * pixels.x / 2, 0)
	drag(point, half_turn)
	app._tick_home_showcase(0)
	check(camera.basis.z.dot(initial.basis.z) < -0.9, "drag reaches opposite side")
	if out != "": await capture(out, "opposite")
	drag(point, -half_turn)
	app._tick_home_showcase(0)
	check(camera.transform.is_equal_approx(initial), "reversing a drag restores the shot")
	for sign_y in [1, -1]:
		drag(point, Vector2(0, sign_y * pixels.y))
		app._tick_home_showcase(0)
		var eye := (camera.position - orbit._center).normalized()
		check(eye.dot(Vector3.UP) * sign_y > 0.9999 and camera.basis.is_finite()
			and camera.unproject_position(orbit._center).distance_to(point) < 0.1, "centered vertical view %d" % sign_y)
		check((mask == camera.cull_mask) == (sign_y == 1), "below deck isolates model")
		if out != "": await capture(out, "top" if sign_y == 1 else "belly")
	mouse(point, false)
	var held := camera.transform
	for i in 100: app._tick_home_showcase(0.05)
	check(not orbit.moving and held == camera.transform and scene.airplane.root.transform == parked,
		"released inspection holds camera and model still")
	var choices: Array = app.home.livery_choices()
	if choices.size() > 1:
		check(scene.show_aircraft(app.home.selected_id(), choices[1].id) and orbit.isolated
			and camera.transform.is_equal_approx(held) and scene._inspection_model == scene.airplane.root.get_instance_id(),
			"paint swap retains the isolated angle and includes the new model")
		if out != "": await capture(out, "repaint")
		check(scene.show_aircraft(app.home.selected_id(), app.home.livery_id), "restore paint")
	mouse(point, true, MOUSE_BUTTON_WHEEL_UP)
	mouse(point, false, MOUSE_BUTTON_WHEEL_UP)
	app._tick_home_showcase(0)
	check(camera.position.distance_to(orbit._center) < held.origin.distance_to(orbit._center), "wheel zooms toward model")
	mouse(point, true, MOUSE_BUTTON_WHEEL_DOWN)
	mouse(point, false, MOUSE_BUTTON_WHEEL_DOWN)
	app._tick_home_showcase(0)
	check(camera.transform.is_equal_approx(held), "opposite wheel steps cancel")
	mouse(point, true, MOUSE_BUTTON_LEFT, true)
	mouse(point, false)
	app._tick_home_showcase(0)
	check(camera.transform.is_equal_approx(initial) and camera.cull_mask == mask and not orbit.manual,
		"double click restores shot and visibility")
	mouse(point, true)
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	drag(point, half_turn)
	mouse(point, false)
	app._tick_home_showcase(0)
	check(camera.transform.is_equal_approx(initial) and not orbit._dragging and not orbit.manual,
		"focus loss cancels capture without locking cinematic travel")
	mouse(point, true)
	app.open_help()
	drag(point, half_turn)
	mouse(point, false)
	app._tick_home_showcase(0)
	check(not orbit._dragging and not orbit.manual, "modal cancels drag")
	app.close_help()
	orbit.seek(0)
	app._tick_home_showcase(0)


func run() -> void:
	pit_clearance()
	shelf_and_frame()
	await projection()
	var driver := Driver.new(self)
	root.size = Vector2i(1920, 1080)
	var prefs: Dictionary = Preferences.DEFAULTS.duplicate(true)
	prefs.first_flight_hint_seen = true
	prefs.check_updates = false
	prefs.time_of_day = "day"
	prefs.random_sky_on_start = false
	prefs.paint_favorites[prefs.aircraft] = ""
	check(Preferences.save_to(PREFS, prefs) == OK, "isolated profile")
	var app := Shell.new()
	app.preferences_path = PREFS
	app.user_args = PackedStringArray()
	app.home_flight_prefetch_mode = "off"
	app.home_preview_lookahead = false
	root.add_child(app)
	await driver.settle()
	var scene: Node3D = app.home_scene
	var orbit: Orbit = scene.showcase
	check(scene.camera.get_meta(&"openrc_optics") == "lens", "Home uses lens optics")
	var no_damage := true
	for item: Node in scene.get_node("Field").find_children("cell_*", "MeshInstance3D", true, false):
		no_damage = no_damage and not item.has_meta("damage_pristine_mesh")
	check(no_damage, "no destructible cell copies")
	var parked: Transform3D = scene.airplane.root.transform
	check(on_bench(scene), "Stik wheels sit on the tabletop")
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--orbit-out=") and DisplayServer.get_name() != "headless":
			out = arg.trim_prefix("--orbit-out=")
	await manual_views(app, out)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out=") and DisplayServer.get_name() != "headless":
			await shadow_views(app, arg.trim_prefix("--out="))
	var top: Mesh = scene._bench.mesh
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
		if flag == "hangar":
			app.home._select_page(1)
			await driver.settle()
		for i in 100: app._tick_home_showcase(0.04)
		check(orbit.phase == stopped and not orbit.moving, "hold " + flag)
		if flag == "covered": app.close_help()
		if flag in ["static", "reduced"]:
			var point: Vector2 = app.home.showcase_area().get_center() * root.get_visible_rect().size
			var before: Transform3D = scene.camera.transform
			mouse(point, true)
			drag(point, Vector2(150, 0))
			mouse(point, false)
			app._tick_home_showcase(0)
			check(orbit.manual and scene.camera.transform != before, "deliberate inspection with " + flag)
			orbit.reset_view()
			app._tick_home_showcase(0)
		if flag == "hangar":
			check(scene.camera.basis.z.y > sin(deg_to_rad(14.0))
				and fits(scene.camera, parked, scene._presentation.bounds, app.home.showcase_area()),
				"Hangar looks down past the model towards the parked fleet")
			app.home._select_page(0)
	var paint: String = app.home.livery_id
	app.open_livery_picker()
	await driver.settle()
	var gallery: Node = app.screens.top()
	check(app.screens.is_top("liveries"), "opened skin gallery")
	if app.screens.is_top("liveries"):
		var point: Vector2 = gallery.showcase_area().get_center() * root.get_visible_rect().size
		var previous: Transform3D = scene.camera.transform
		mouse(point, true)
		drag(point, Vector2(100, 0))
		mouse(point, false)
		app._tick_home_showcase(0)
		check(orbit.manual and previous != scene.camera.transform, "drag beside gallery")
		if out != "": await capture(out, "gallery")
		gallery._inspect.pressed.emit()
		for i in 80: app._tick_home_showcase(0.04)
		check(orbit.phase == 16.0 and app.home.livery_id == paint, "inspection holds angle without changing skin")
		check(fits(scene.camera, parked, scene._presentation.bounds, gallery.showcase_area()), "fits beside skin gallery")
		app.close_livery_picker()
	check(pit_lap(scene, app.home.showcase_area()), "Stik stays framed with the eye inside the pit clearing for a full lap")
	orbit.seek(91.1)
	app._tick_home_showcase(0.01)
	var forward: Vector3 = -scene.camera.basis.z
	var lake: Dictionary = LakeLoader.load_from().lake
	var bearing := atan2(lake.origin_east_m - parked.origin.x, lake.origin_north_m + parked.origin.z)
	check(absf(angle_difference(atan2(forward.x, -forward.z), bearing)) < 0.002, "lake bearing from pits")
	check(fits(scene.camera, parked, scene._presentation.bounds, app.home.showcase_area()), "Stik fits beside controls")
	check(top == scene._bench.mesh and on_bench(scene), "one mesh through orbit, panels and inspection")
	var bench: Bench = scene._bench
	var projector: Node = scene._shadow.get_node("ProjectedShadow")
	Settings.apply({shadow_technique = "shadowcore", shadow_quality = "high"})
	await driver.settle()
	check(bench._core != null and projector.shadow_core != null and projector.receiver.visible
		and not bench._core.receiver.visible and not bench._shade.visible
		and bench._finish.get_shader_parameter("shadow_strength") == 0.0, "one shared screen, no planar table shade")
	var manager: Node = scene.get_node("Field/ProjectedFieldShadows")
	var field: Node = manager.club_map
	check(field != null and field._screen == bench._core._screen and not field.receiver.visible
		and field._screen.get_shader_parameter("field_map") == field.viewport.get_texture()
		and field._screen.get_shader_parameter("bench_map") == bench._core.viewport.get_texture(),
		"the Club, workbench and aircraft share one screen with independent maps")
	var depth := bench._core
	var draws: int = projector.redraw_count
	orbit.seek(42.0)
	app._tick_home_showcase(0.02)
	var center: Vector2 = app.home.showcase_area().get_center() * root.get_visible_rect().size
	mouse(center, true)
	drag(center, Vector2(100, -700))
	mouse(center, false)
	app._tick_home_showcase(0)
	await driver.settle()
	var reset: Button = app.home.reset_view
	check(reset.is_visible_in_tree() and orbit.isolated and projector.redraw_count == draws,
		"manual view offers reset and reuses the shadow map")
	# Force a rejected cinematic pose to exercise the fixed-framing fallback on reset.
	var clearance := orbit._clearance
	orbit._clearance = Rect2(1000, 1000, 1, 1)
	var click := reset.get_global_rect().get_center()
	mouse(click, true)
	mouse(click, false)
	app._tick_home_showcase(0)
	check(not orbit.manual and not reset.visible and not orbit.isolated
		and scene.camera.cull_mask == scene._scene_mask and scene.camera.position.y > Bench.HEIGHT,
		"reset restores field and a safe pose even when the cinematic view is blocked")
	orbit._clearance = clearance
	orbit.seek(42.0)
	app._tick_home_showcase(0)
	Settings.apply({shadow_technique = "shadowcore", shadow_quality = "high", shadow_softness = "hard"})
	check(manager.club_map == field and bench._core == depth and projector.redraw_count == draws,
		"orbit and filtering reuse all three maps")
	Settings.apply({shadow_technique = "shadowcore", shadow_aircraft_cue = "off"})
	check(not projector.receiver.visible and (bench._core.receiver.visible != manager.club_map.receiver.visible)
		and bench._core._screen == manager.club_map._screen, "cue off keeps one screen for both scenery layers")
	Settings.apply({shadow_technique = "shadowcore", shadow_aircraft_cue = "vertical"})
	check(projector.shadow_core == null and (bench._core.receiver.visible != manager.club_map.receiver.visible) and not bench._shade.visible
		and bench._finish.get_shader_parameter("shadow_strength") > 0.0, "vertical aid with depth table")
	Settings.apply({shadow_technique = "shadowcore", shadow_quality = "low"})
	check(bench._core.viewport.size.x == 512 and projector.viewport.size.x == 512, "low map budget")
	check(bench._core._rows == bench._core._fit.fit(bench.global_transform, bench.mesh.get_aabb(), bench._sun, 512),
		"bench fit matches the allocated grid")
	var original: String = app.home.selected_id()
	var standard_near: float = scene.camera.near
	for id: String in GroundCatalog.IDS + ["glider_trainer", "openrc-fpv5-x1"]:
		await select_vehicle(app, driver, id)
		var model: Transform3D = scene.airplane.root.transform
		var bounds: AABB = scene._presentation.bounds
		if GroundCatalog.contains(id):
			var corners := {}
			for contact: Vector3 in scene._presentation.contacts:
				corners[Vector2(signf(contact.x), signf(contact.z))] = true
			check(corners.size() == 4, id + " has support at all four corners")
		check(on_bench(scene) and is_equal_approx((model * bounds).position.y, bench.position.y + Bench.HEIGHT),
			id + " touches the deck without a gap or penetration")
		check(pit_lap(scene, app.home.showcase_area()), id + " stays framed for a full lap above the deck")
		if id == "neve-360": # Home may draw any of its bodies, and the lowest is under 19 cm tall.
			for body: String in ["veloce_gt", "apex_86", "khepri", "glacier"]:
				check(scene.show_aircraft(id, body) and pit_lap(scene, app.home.showcase_area()),
					id + " " + body + " stays framed for a full lap above the deck")
			check(scene.show_aircraft(id, app.home.livery_id), id + " returns to the chosen body")
		if out != "": await capture(out, id)
	await select_vehicle(app, driver, "rc-blimp-5m")
	check(not bench.visible and scene.camera.position.z < -9.0, "the oversized blimp stays on the runway")
	check(is_equal_approx(scene.camera.near, standard_near), "leaving the quad restores the normal near plane")
	check(bench._core == null and manager.club_map != null and manager.club_map._layers.maps.size() == 1
		and manager.club_map._screen.get_shader_parameter("bench_map") == null, "ground preview only releases table depth")
	var ground_point: Vector2 = app.home.showcase_area().get_center() * root.get_visible_rect().size
	mouse(ground_point, true)
	drag(ground_point, Vector2(50, -1200))
	mouse(ground_point, false)
	app._tick_home_showcase(0)
	check(orbit.isolated and scene.camera.position.y < 0, "ground model can be inspected from below")
	if out != "": await capture(out, "ground")
	await select_vehicle(app, driver, "xcell-60-research")
	check(on_bench(scene), "helicopter skids fit the worktop")
	check(not orbit.manual and scene.camera.cull_mask == scene._scene_mask, "new aircraft exits isolated inspection")
	await driver.settle()
	check(bench._core != null and bench._core._copies[bench][0].mesh == bench.mesh
		and not bench._core.receiver.visible, "helicopter binds the resized table")
	await select_vehicle(app, driver, original)
	check(app.home.livery_id == paint and on_bench(scene)
		and scene.airplane.root.transform.is_equal_approx(parked), "return restores seating without accumulating height")
	var parent := scene.get_parent()
	parent.remove_child(scene)
	check(bench._core == null and not scene._shadow.has_meta("club_shadow_map"), "detached Home releases bench depth")
	Settings.apply({shadow_technique = "shadowcore", shadow_quality = "high"})
	parent.add_child(scene)
	await driver.settle()
	check(bench._core != null and bench._core.viewport.size.x == 1024 and not bench._core.receiver.visible
		and bench._core._layers.aircraft == scene._shadow.get_node("ProjectedShadow").receiver
		and manager.club_map != null and manager.club_map._screen == bench._core._screen,
		"retained Home rebinds all three maps at the new quality")
	Settings.apply({shadow_technique = "off"})
	check(manager.club_map == null and bench._core == null and not bench._shade.visible and not scene._shadow.get_node("ProjectedShadow").receiver.visible,
		"global off retires all three shadows")
	Settings.apply({shadow_technique = "projected"})
	check(bench._shade.visible and bench._finish.get_shader_parameter("shadow_strength") > 0.0,
		"projected restores the original table and deck")
	check(bench._lantern == null, "a raster workbench does not allocate work lights")
	var timber := CasterColor.resolve(bench)
	check(not timber.fallback and timber.color.r > timber.color.g and timber.color.g > timber.color.b,
		"reflections see warm boards on the combined table mesh")
	var lighting := {field_lighting = "club", field_activation = "auto"}
	bench.prepare_tracing(lighting, 45.0)
	check(bench._lantern == null, "daylight needs no work lights")
	bench.prepare_tracing(lighting, -18.0)
	check(not bench._lantern.visible and bench._shade.visible, "while binding, keep the original shade and lighting")
	bench.set_traced(true)
	check(bench._lantern.visible and not bench._shade.visible and bench._task_light.light_energy > 0.0
		and bench._work_light.light_energy > 0.0, "confirmed table replaces its shade and lights the model")
	check(bench._rim_light.is_visible_in_tree() and bench._rim_light.light_energy > 0.0
		and bench._rim_light.light_energy < bench._task_light.light_energy, "night adds a weaker cross-light")
	var original_size := bench.deck_size
	for length_m in [2.0, 2.65, 3.3]:
		bench.deck_size.x = length_m
		bench.prepare_tracing(lighting, -18.0)
		var rim := bench._lantern.position + bench._rim_light.position
		var key := bench._lantern.position + bench._task_light.position
		var target := Vector3.UP * (Bench.HEIGHT + 0.18)
		check(key.z * rim.z < 0.0 and absf(rim.z) > bench.deck_size.y * 0.5
			and key.y > target.y and (-bench._task_light.basis.z).is_equal_approx((target - key).normalized()),
			"night beams cross from opposite sides with the low lamp beyond the %.2f m deck" % length_m)
		check(rim.y > Bench.HEIGHT and rim.y < Bench.HEIGHT + 0.25
			and (-bench._rim_light.basis.z).is_equal_approx((target - rim).normalized()),
			"night rim grazes the gear on a %.2f m deck" % length_m)
	bench.deck_size = original_size
	bench.prepare_tracing(lighting, -18.0)
	bench.set_traced(false)
	check(not bench._lantern.visible and bench._shade.visible, "releasing the table restores raster lighting")
	bench.prepare_tracing(lighting, -4.0)
	bench.set_traced(true)
	check(bench._lantern.visible and not bench._rim_light.visible, "blue hour retires the night light")
	bench.set_traced(false)
	lighting.field_activation = "off"
	bench.prepare_tracing(lighting, -18.0)
	bench.set_traced(true)
	check(not bench._lantern.visible, "the field lights switch also disables work lights")
	bench.set_traced(false)
	bench.light_table(lighting, -18.0)
	check(not bench._lantern.visible, "the field lights switch keeps a raster table dark too")
	lighting.field_activation = "auto"
	bench.light_table(lighting, -18.0)
	check(bench._lantern.visible and bench._task_light.light_energy > 0.0 and bench._shade.visible, "after dark a raster table lights the model")
	var policy := bench.ScenePolicy
	var level: int = policy.level
	for detail in [1, 2, 3, 4, 5]:
		policy.level = detail
		bench.light_table(lighting, -18.0)
		bench.prepare_tracing(lighting, -18.0)
		for traced in [true, false]:
			bench.set_traced(traced)
			check(bench._lantern.visible and bench._task_light.visible and bench._task_light.light_energy > 0.0
				and bench._work_light.visible == (detail >= 3) and bench._rim_light.visible == (detail >= 4),
				"detail %d keeps its overhead, lantern and rim policy across ownership changes (traced %s)" % [detail, traced])
	policy.level = level
	bench.light_table(lighting, 45.0)
	check(not bench._lantern.visible, "by day the raster table has no lamps")
	Settings.apply({})
	await driver.close_app(app)
	for suffix in ["", ".display", ".controllers", ".legacy_rc"]:
		var path := ProjectSettings.globalize_path(PREFS + suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	print("Home showcase: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func capture(out: String, label: String) -> Image:
	for frame in 5:
		await RenderingServer.frame_post_draw
	if label in ["opposite", "top", "belly", "repaint", "gallery", "ground"]:
		print("Inspection %s at %s, %d draws, %d primitives" % [label, root.size,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	var image := root.get_texture().get_image()
	check(image.save_png(out.path_join(label + ".png")) == OK, "capture " + label)
	return image


func shadow_views(app: Node, out: String) -> void:
	var scene: Node3D = app.home_scene
	var bench: Bench = scene._bench
	var camera: Camera3D = scene.camera
	var pose := camera.transform
	var fov := camera.fov
	app.set_process(false)
	await capture(out, "automatic")
	Settings.apply({shadow_technique = "shadowcore", shadow_quality = "high"})
	var opening := await capture(out, "menu")
	var projector: Node = scene._shadow.get_node("ProjectedShadow")
	var native: bool = projector.shadow_core.native_fit()
	print("Home ShadowCore native=", native)
	check(native or not OS.get_cmdline_user_args().has("--require-native"), "Home C++ fit")
	var screen: ShaderMaterial = projector.receiver.material_override
	await isolate(out, "menu", opening, screen, "field_opacity")
	var phase: float = scene.showcase.phase
	scene.showcase.seek(12.0)
	scene.update_showcase(0.0, false, app.home.showcase_area())
	var orbit := await capture(out, "orbit")
	await isolate(out, "orbit", orbit, screen, "field_opacity")
	scene.showcase.seek(phase)
	app.home.hide()
	for view in [["pits", Vector3(46, 4, 10), Vector3(35, 1, 19)],
			["club", Vector3(10, 7, 11), Vector3(0, 1.5, 22)],
			["parking", Vector3(0, 12, 28), Vector3(-10, 0, 42)]]:
		camera.position = view[1]
		camera.look_at(view[2])
		camera.fov = 54
		var shot := await capture(out, view[0])
		await isolate(out, view[0], shot, screen, "field_opacity")
	var tools := Vector3(bench.deck_size.x * 0.5 - 0.162, Bench.HEIGHT, -bench.deck_size.y * 0.5 + 0.17)
	for view in [
			["deck", Vector3(1.5, 2.5, -1.2), Vector3(0, Bench.HEIGHT, 0), "opacity"],
			["tools", tools + Vector3(0.2, 0.34, -0.16), tools, "bench_opacity"],
			["shelf", Vector3(0, 0.55, 1.5), Vector3(0, 0.38, 0), "bench_opacity"],
			["ground", Vector3(2, 1.8, 2), Vector3(0, 0.35, 0), "bench_opacity"]]:
		camera.position = bench.to_global(view[1])
		camera.look_at(bench.to_global(view[2]))
		camera.fov = 46.0
		var shaded := await capture(out, view[0])
		await isolate(out, view[0], shaded, screen, view[3])
	camera.transform = pose
	camera.fov = fov
	app.home.show()
	Settings.apply({})
	app.set_process(true)


func isolate(out: String, label: String, shaded: Image, screen: ShaderMaterial, parameter: String) -> void:
	var strength: float = screen.get_shader_parameter(parameter)
	screen.set_shader_parameter(parameter, 0.0)
	var base := await capture(out, label + "_without")
	screen.set_shader_parameter(parameter, strength)
	var samples := 0
	for y in range(0, base.get_height(), 4):
		for x in range(0, base.get_width(), 4):
			if base.get_pixel(x, y).get_luminance() - shaded.get_pixel(x, y).get_luminance() > 0.025:
				samples += 1
	print("Home ", label, " shaded samples=", samples)
	check(samples > 100, "isolated " + label + " shadow")
