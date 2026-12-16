## Rendered Club smoke check. Run with -- --require-native to require the
## C++ fitter. --out=<directory> saves the runway and depth map for inspection.
extends SceneTree

const Field := preload("res://render/field.gd")
const Scenery := preload("res://scenery/scenery.gd")
const Detail := preload("res://render/field_detail_preferences.gd")
const Population := preload("res://scenery/population.gd")
const Flight := preload("res://main.gd")
const FlightSession := preload("res://sim/flight_session.gd")
const Settings := preload("res://render/shadow_settings.gd")
const Preferences := preload("res://app_state/display_preferences.gd")
const Screen := preload("res://ui/settings_screen.gd")
const PREFS := "user://check_shadow_core_club.cfg"
const CLUB_VIEWS := [
	["pits", Vector3(-32, 9, 4), Vector3(-32, 1, 21)],
	["parked", Vector3(-52, 3, 12), Vector3(-48, 0.6, 19)],
	["parking", Vector3(0, 12, 28), Vector3(-10, 0, 42)],
	["shed", Vector3(-28, 5, 35), Vector3(-33, 1, 40)],
	["pavilion", Vector3(10, 7, 11), Vector3(0, 1.5, 22)],
	["fence", Vector3(9, 4, -8), Vector3(7, 0, 1)]]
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
	var quality: OptionButton = screen.find_child("ShadowQuality", true, false)
	quality.select(Settings.QUALITY.find("high"))
	quality.item_selected.emit(quality.selected)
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
	await _check_scenery(flight, projector)
	await _check_detail(flight, projector, screen)
	_select(screen, "auto")
	await _capture("restored")
	if not _out.is_empty():
		var camera: Camera3D = flight._camera
		var pose := camera.transform
		var fov := camera.fov
		camera.fov = 54
		for view in CLUB_VIEWS:
			camera.position = view[1]
			camera.look_at(view[2])
			await _capture(view[0] + "_automatic")
		camera.transform = pose
		camera.fov = fov
	_check(projector.shadow_core == null and projector.receiver.mesh is PlaneMesh and Settings.effective().native,
		"automatic restored the original receiver and sun")
	_check(not flight._shadow.has_meta("club_shadow_map"), "Automatic releases Club depth")
	_check(flight.session.sim.tick == tick, "no simulation steps during held preview")
	screen._revert()
	await _frames()
	_check(projector.shadow_core != null, "revert reactivates saved technique")
	await _check_camera_cuts(flight, projector)
	screen.free()
	flight.process_mode = Node.PROCESS_MODE_INHERIT
	flight.session.release("loading")
	flight.session.resume()
	await _frames()
	_check(flight.session.sim.tick > tick and projector.shadow_core != null, "flight advances with ShadowCore")
	await _capture("flying")
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	flight._hud.hide()
	flight._panel.get_parent().hide()
	var held_tick: int = flight.session.sim.tick
	await _check_wind(flight._field_node, flight._camera)
	_check(flight.session.sim.tick == held_tick, "wind fixture leaves simulation held")
	flight.free()
	DirAccess.remove_absolute(path)
	await process_frame
	print("ShadowCore Club ", "FAIL" if _failed else "PASS")
	quit(1 if _failed else 0)


func _check_camera_cuts(flight: Node, projector: Node) -> void:
	# Drive the real camera rig at fixed presentation poses. Do not advance
	# the simulation or depend on elapsed render time to reach the same view.
	var original: Dictionary = flight._last_render_pose
	var rig: RefCounted = flight._rig
	var prior: String = rig.view
	var controls: Dictionary = flight.session.surfaces()
	var angle: float = flight._airplane.propeller.rotation.z * float(flight._airplane.get("propeller_spin_sign", 1.0))
	var pose := original.duplicate()
	pose.basis = Basis(Vector3.UP, PI)
	pose.vel = Vector3(0, 0, 12)
	for sample in [["fpv", -800.0], ["fpv", -7.0], ["chase", -7.0]]:
		_check(rig.set_view(sample[0]), "select " + sample[0])
		pose.pos = Vector3(7.0, 1.8, sample[1])
		flight._render_pose(pose, controls, angle)
		await RenderingServer.frame_post_draw
		var field: Node = flight._field_node.get_node("ProjectedFieldShadows").club_map
		var near_club: bool = sample[1] > -10.0
		_check(projector.receiver.visible and (field.detail._screen.get_shader_parameter("field_opacity") > 0.0) == near_club,
			"first frame follows the active " + sample[0] + " camera")
		await _capture(sample[0] + ("_near" if near_club else "_far"))
	rig.set_view(prior)
	flight._render_pose(original, controls, angle)


func _check_scenery(flight: Node, projector: Node) -> void:
	var manager: Node = flight._field_node.get_node("ProjectedFieldShadows")
	var field: Node = manager.club_map
	_check(field != null, "Club scenery depth active")
	if field == null:
		return
	var camera: Camera3D = flight._camera
	var pose := camera.transform
	var fov := camera.fov
	_check(field._fit.native_fit() == projector.shadow_core.native_fit(), "same fitter for aircraft and Club")
	for item in manager.projectors:
		_check(field.replaced.has(item) and not item.receiver.visible, "retire " + item.name)
	var map: Image = field.viewport.get_texture().get_image()
	_check(map.get_used_rect().has_area(), "nonempty Club depth")
	if not _out.is_empty():
		_check(map.save_png(_out.path_join("club_depth.png")) == OK, "Club depth capture")
	_check(not field.receiver.visible and projector.receiver.visible, "aircraft and Club share one receiver")
	projector.receiver.visible = false
	_check(field.receiver.visible, "Club survives hidden aircraft")
	camera.fov = 54
	for view in CLUB_VIEWS:
		camera.position = view[1]
		camera.look_at(view[2])
		var shaded := await _capture(view[0])
		var layers: int = field.receiver.layers
		field.receiver.layers = 0
		var base := await _capture(view[0] + "_without")
		field.receiver.layers = layers
		var shadow := 0
		var lit := 0
		for y in range(0, base.get_height(), 4):
			for x in range(0, base.get_width(), 4):
				var delta := base.get_pixel(x, y).get_luminance() - shaded.get_pixel(x, y).get_luminance()
				if delta > 0.04:
					shadow += 1
				elif absf(delta) < 0.01:
					lit += 1
		print("Club ", view[0], " shaded=", shadow, " lit=", lit)
		_check(shadow > 100 and lit > shadow, view[0] + " scenery and lit controls")
	camera.transform = pose
	camera.fov = fov
	projector.receiver.visible = true
	await _check_groups(field)
	await _check_damage(flight._field_node, manager)


# Isolate depth draws. A wide shot alone can pass even if a whole class
# (especially the aircraft parked under the shelter) contributes no depth.
func _check_groups(field: Node) -> void:
	var groups := {"trees": [], "shelters": [], "parked": [], "people": [], "vehicles": [], "fence": [],
		"shed_roof": [], "shed_cell": [], "pavilion_roof": [], "pavilion_cell": [],
		"poles": [], "housings": [], "posts": [], "firepit": []}
	var buildings := {"prop:shed:00": "shed", "prop:pavilion:00": "pavilion"}
	for source: Node in field._copies:
		var group := ""
		match source.get_parent().name:
			&"BuildingRoofs":
				var id: String = source.get_meta("damage_motion_id", "")
				if buildings.has(id):
					group = buildings[id] + "_roof"
			&"ParkedAircraft": group = "parked"
			&"Population": group = "people" if source.get_meta("source_asset") in Population.HUMAN_POSES else "vehicles"
			&"ImportedVegetationBatches":
				if source.is_in_group(Detail.TREES):
					group = "trees"
		if str(source.name).begins_with("cell_"):
			for part: Dictionary in source.get_meta("damage_ranges", []):
				if buildings.has(part.id):
					group = buildings[part.id] + "_cell"
					break
		elif str(source.name).begins_with("PitShelter_"):
			group = "shelters"
		elif source.name == "flightline_barrier":
			group = "fence"
		elif source.get_meta("physical_structure", false):
			group = "poles"
		elif source.name == "HousingAndArm":
			group = "housings"
		elif source.name == "RunwayFixtureHardware":
			group = "posts"
		elif source.name in [&"campfire-pit", &"wood"]:
			group = "firepit"
		if not group.is_empty() and source.is_visible_in_tree():
			groups[group].append_array(field._copies[source])
	for key in groups:
		for proxy in field.viewport.get_children():
			if proxy is GeometryInstance3D:
				proxy.visible = proxy in groups[key]
		field.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var rect: Rect2i = field.viewport.get_texture().get_image().get_used_rect()
		print("Club ", key, " draws=", groups[key].size(), " depth=", rect)
		_check(not groups[key].is_empty() and rect.has_area(), key + " cast depth")
	for source: Node in field._copies:
		field._visibility(source)
	await _frames()
	for source: Node3D in field._copies:
		if source.is_in_group(Detail.TREES) and source.is_visible_in_tree():
			source.visible = false
			_check(field._copies[source].all(func(node: Node3D) -> bool: return not node.visible),
				"hidden tree batch retires every shadow copy")
			source.visible = true
			_check(field._copies[source].all(func(node: Node3D) -> bool: return node.visible),
				"visible tree batch restores every shadow copy")
			await _frames()
			break


func _check_damage(field_node: Node3D, manager: Node) -> void:
	var scenery := field_node.get_node("Scenery")
	var shelter := scenery.find_child("PitShelter_*", false, false)
	var ranges: Array = shelter.get_meta("damage_ranges", [])
	_check(not ranges.is_empty(), "destructible shelter")
	if ranges.is_empty():
		return
	var before: Image = manager.club_map.viewport.get_texture().get_image()
	Scenery.apply_damage(field_node, {ranges[0].id: {"state": "broken"}})
	await _frames()
	var damaged: Image = manager.club_map.viewport.get_texture().get_image()
	_check(before.get_data() != damaged.get_data(), "damage changes Club depth")
	Scenery.apply_damage(field_node, {})
	await _frames()
	var restored: Image = manager.club_map.viewport.get_texture().get_image()
	_check(before.get_data() == restored.get_data(), "repair restores Club depth")


func _check_detail(flight: Node, projector: Node, screen: CanvasLayer) -> void:
	var manager: Node = flight._field_node.get_node("ProjectedFieldShadows")
	var camera: Camera3D = flight._camera
	var pose := camera.transform
	var fov := camera.fov
	var detail: Node = manager.club_map.detail
	var plants: Node3D = flight._field_node.get_node("NearGrass")
	var tallest := 0.0
	var target := Vector3.ZERO
	for plant: Dictionary in plants.get_meta("placements", []):
		if plant.height_m > tallest:
			tallest = plant.height_m
			target = plant.transform.origin
	_check(tallest > 0.0, "real grass placement")
	camera.position = target + Vector3(0.25, 0.46, 0.55)
	camera.look_at(target)
	await _frames()
	_check(detail.grass != null and detail.grass.size.x == 1024, "high grass target")
	if detail.grass != null:
		await _isolated_layer(detail, "grass")
		var grass_draws: int = detail.grass_redraw_count
		projector.receiver.visible = false
		_check(detail.grass_redraw_count == grass_draws
			and detail._screen.get_shader_parameter("grass_opacity") > 0.0, "grass survives handoff without redrawing")
		projector.receiver.visible = true
		_check(detail.grass_redraw_count == grass_draws, "grass reuses depth on return")
		camera.look_at(camera.position + Vector3(0.1, 1.0, 0))
		await _frames()
		_check(detail.grass.size.x == 2, "sky view releases grass target")
		camera.look_at(target)
		await _frames()
		_check(detail.grass.size.x == 1024, "returning to the ground restores the grass map")
		camera.position.y += 30.0
		await _frames()
		_check(detail.grass.size.x == 2, "high camera releases grass target")
	if OS.get_cmdline_user_args().has("--companions=1"):
		_check(flight.companions != null, "requested companion admitted")
	if flight.companions != null:
		var model: Node3D = flight.companions.agents[0].view.root
		var sun: Vector3 = manager.club_map._sun
		target = model.global_position - sun * (model.global_position.y / sun.y)
		camera.position = target + Vector3(0.4, 3.4, 2.6)
		camera.look_at(target)
		await _frames()
		print("Traffic model=", model.global_position, " shadow=", target)
		_check(not camera.is_position_in_frustum(model.global_position), "companion beyond the camera")
		_check(detail.traffic.has(0), "offscreen companion projects into view")
		await _isolated_layer(detail, "traffic0")
		if detail.traffic.has(0):
			var draws: int = detail.traffic[0].redraw_count
			await _frames()
			_check(detail.traffic[0].redraw_count == draws, "stationary traffic reuses depth")
			projector.receiver.visible = false
			var field: Node = manager.club_map
			var distance: OptionButton = screen.find_child("ShadowDistance", true, false)
			var softness: OptionButton = screen.find_child("ShadowSoftness", true, false)
			for setting in [[distance, "near"], [softness, "hard"], [distance, "auto"], [softness, "auto"]]:
				var option: OptionButton = setting[0]
				for index in option.item_count:
					if option.get_item_metadata(index) == setting[1]:
						option.select(index)
						option.item_selected.emit(index)
						break
				await _frames()
				_check(field == manager.club_map, "distance and filter preserve field resources")
				if field != manager.club_map:
					return
				_check(field.receiver.visible and detail.traffic[0].redraw_count == draws,
					"traffic alone keeps the shared receiver")
				_check(detail.traffic[0].core_profile.range_m == field.profile.range_m
					and detail.traffic[0].core_profile.soft == field.profile.soft, "traffic inherits live settings")
				if setting[1] == "hard":
					_check(not field.profile.soft and field.profile.range_m == 100.0
						and detail._screen.get_shader_parameter("field_opacity") == 0.0, "near excludes the distant Club")
			camera.position = Vector3(0, 10, -1100)
			camera.look_at(camera.position + Vector3.FORWARD)
			await _frames()
			_check(not field.receiver.visible and not detail.has_layers(), "empty view skips the full-screen pass")
			camera.transform = pose
			await _frames()
			_check(field.receiver.visible, "paused camera cut restores the field")
			projector.receiver.visible = true
	camera.transform = pose
	camera.fov = fov
	var picker: OptionButton = screen.find_child("ShadowQuality", true, false)
	for tier in ["low", "medium", "high", "ultra", "current"]:
		var index := Settings.QUALITY.find(tier)
		picker.select(index)
		picker.item_selected.emit(index)
		await _frames()
		var budget: Dictionary = Settings.core_profile()
		_check(manager.club_map.viewport.size.x == budget.field and projector.viewport.size.x == budget.player,
			"live field and aircraft budget " + tier)
		if tier == "low":
			_check(manager.club_map.detail.grass == null and manager.club_map.detail.traffic.is_empty(),
				"Low has no grass or companion pass")
		if tier == "medium":
			_check(manager.club_map.detail.grass == null, "Medium has no grass pass")
		print("Club budget ", tier, " ", budget)
		if not _out.is_empty() and tier != "current":
			camera.position = Vector3(9, 2.4, -8)
			camera.look_at(Vector3(7, 0.4, 1))
			await _capture("quality_" + tier)
			camera.transform = pose
	_select(screen, "off")
	_check(manager.club_map == null and projector.shadow_core == null, "Off releases every depth pass")
	if not _out.is_empty():
		camera.position = Vector3(9, 2.4, -8)
		camera.look_at(Vector3(7, 0.4, 1))
		await _capture("quality_off")
		camera.transform = pose


func _check_wind(owner: Node3D, camera: Camera3D) -> void:
	# The calm flag hangs almost edge-on to the stock sun. Drive the normal
	# presentation wind path after the flight checks for a readable silhouette.
	var field: Node = owner.get_node("ProjectedFieldShadows").club_map
	var detail: Node = field.detail
	var wind := [0.0, 7.0, 0.0]
	Field.reset_wind(owner, 0.0, wind)
	for step in range(1, 241):
		Field.advance_wind(owner, step / 120.0, wind)
	Field.update_wind(owner, 2.0, Vector3(7, 0, 0))
	camera.near = 0.05
	camera.position = Vector3(0, 20, 0)
	camera.look_at(camera.position + Vector3(0.0, 1.0, -0.1))
	var mast := owner.get_parent().get_node("FieldLights/field_mast_pole")
	field._visibility(mast)
	await _frames()
	_check(not field._copies[mast][0].visible, "an upward view skips the dirty light hardware")
	camera.position = Vector3(8, 5, -3)
	camera.look_at(Vector3(6, 0, 2))
	await RenderingServer.frame_post_draw
	_check(field._copies[mast][0].visible, "a camera cut restores light hardware")
	if not _out.is_empty():
		await _capture("mast")
	var sun: Vector3 = field._sun
	for slot in ["flag", "sock"]:
		_check(detail.wind.has(slot), "wind caster " + slot)
		if not detail.wind.has(slot):
			continue
		var cue: RefCounted = detail.wind[slot]
		var tip: Vector3 = cue.source.global_position
		if slot == "sock":
			tip.y += cue.source.get_meta("windsock_dimensions").height_m
		var ground := tip - sun * (tip.y / sun.y)
		camera.position = ground + Vector3(0, 4.2, -3)
		camera.look_at(ground + Vector3.RIGHT)
		camera.fov = 50
		await RenderingServer.frame_post_draw
		_check(not camera.is_position_in_frustum(tip) and cue.viewport != null and cue.viewport.size.x == field.profile.wind,
			slot + " projects into view on the first frame with its attachment offscreen")
		await _isolated_layer(detail, slot)
		var draws: int = cue.redraw_count
		if not _out.is_empty():
			var center := (ground + tip) * 0.5 + Vector3.RIGHT
			camera.position = center + Vector3(0, 3, 1.5 * tip.y)
			camera.look_at(center)
			await _capture(slot + "_overview")
		camera.position = Vector3(0, 15, -1000)
		camera.look_at(camera.position + Vector3.FORWARD)
		await _frames()
		_check(cue.viewport != null and cue.viewport.size.x == 2 and cue.redraw_count == draws,
			slot + " releases when out of view")


func _isolated_layer(detail: Node, layer: String) -> void:
	var shaded := await _capture(layer)
	detail.set_process(false)
	var material: ShaderMaterial = detail._screen
	var strength: float = material.get_shader_parameter(layer + "_opacity")
	material.set_shader_parameter(layer + "_opacity", 0.0)
	var base := await _capture(layer + "_without")
	material.set_shader_parameter(layer + "_opacity", strength)
	detail.set_process(true)
	var count := 0
	for y in range(0, base.get_height(), 2):
		for x in range(0, base.get_width(), 2):
			if base.get_pixel(x, y).get_luminance() - shaded.get_pixel(x, y).get_luminance() > 0.025:
				count += 1
	print("Club ", layer, " isolated shaded samples=", count)
	_check(count > 40, layer + " contributes visible shade")
