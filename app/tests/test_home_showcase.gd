## UI-25-R3. Projection and handoff checks use deterministic travel, independent of wall time.
extends SceneTree

const Orbit := preload("res://ui/home_showcase.gd")
const Bench := preload("res://ui/home_workbench.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const Landscapes := preload("res://landscapes/catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Preferences := preload("res://app_state/preferences.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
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


func run() -> void:
	pit_clearance()
	shelf_and_frame()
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
	var orbit: Orbit = scene.showcase
	check(scene.camera.get_meta(&"openrc_optics") == "lens", "Home uses lens optics")
	var no_damage := true
	for item: Node in scene.get_node("Field").find_children("cell_*", "MeshInstance3D", true, false):
		no_damage = no_damage and not item.has_meta("damage_pristine_mesh")
	check(no_damage, "no destructible cell copies")
	var parked: Transform3D = scene.airplane.root.transform
	check(on_bench(scene), "Stik wheels sit on the tabletop")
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
		gallery._inspect.pressed.emit()
		for i in 80: app._tick_home_showcase(0.04)
		check(orbit.phase == 16.0 and app.home.livery_id == paint, "inspection holds angle without changing skin")
		check(fits(scene.camera, parked, scene._presentation.bounds, gallery.showcase_area()), "fits beside skin gallery")
		app.close_livery_picker()
	var clearing := Bench.camera_area("club_field").grow(-0.25)
	var clear := true
	for second in 129:
		orbit.seek(second)
		var area: Rect2 = app.home.showcase_area()
		clear = orbit.pose(scene.camera, root.get_visible_rect().size, area) and clear
		var eye: Vector3 = scene.camera.position
		clear = clear and clearing.has_point(Vector2(eye.x, eye.z)) and fits(scene.camera, parked, scene._presentation.bounds, area)
	check(clear, "Stik stays framed with the eye inside the pit clearing for a full lap")
	orbit.seek(91.1)
	app._tick_home_showcase(0.01)
	var forward: Vector3 = -scene.camera.basis.z
	var lake: Dictionary = LakeLoader.load_from().lake
	var bearing := atan2(lake.origin_east_m - parked.origin.x, lake.origin_north_m + parked.origin.z)
	check(absf(angle_difference(atan2(forward.x, -forward.z), bearing)) < 0.002, "lake bearing from pits")
	check(fits(scene.camera, parked, scene._presentation.bounds, app.home.showcase_area()), "Stik fits beside controls")
	check(top == scene._bench.mesh and on_bench(scene), "one mesh through orbit, panels and inspection")
	check(scene.show_aircraft("openrc-fpv5-x1") and not scene._bench.visible
		and scene.airplane.root.position.y < Bench.HEIGHT and scene.camera.position.z < -9.0, "quad returns to ground without the bench")
	check(scene.show_aircraft("xcell-60-research") and on_bench(scene), "helicopter skids fit the worktop")
	check(scene.show_aircraft(app.home.selected_id(), paint) and on_bench(scene)
		and scene.airplane.root.transform.is_equal_approx(parked), "return restores seating without accumulating height")
	await driver.close_app(app)
	for suffix in ["", ".display", ".controllers", ".legacy_rc"]:
		var path := ProjectSettings.globalize_path(PREFS + suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	print("Home showcase: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
