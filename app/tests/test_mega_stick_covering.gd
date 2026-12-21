## MGS-04/08/16. Test the assembled presentation, including the swept axes
## and upper plane that a check of the source GLB alone cannot exercise.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Builder := preload("res://render/airplane.gd")
const Imported := preload("res://aircraft/imported_model.gd")
const Detail := preload("res://render/aircraft_detail.gd")
const Paint := preload("res://render/vehicle_paint.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const Shadow := preload("res://render/projected_shadow.gd")
const HomeScene := preload("res://ui/home_scene.gd")
const Costs := preload("res://ui/home_preview_costs.gd")
const Wreck := preload("res://render/crash/wreck.gd")
const ORIGINALS := {"prisma": 2, "clear_film": 3, "classic_red": 6, "ruby_chrome": 44, "ruby_crystal": 45}
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	var variants := Catalog.variants("mega-stick")
	_expect(variants.size() == 6, "six airframes")
	await _parked_shadow()
	for id: String in variants:
		_variant(id)
	print("Mega Stick covering: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _parked_shadow() -> void:
	var id := "mega-stick-biplane"
	Detail.apply(self, {aircraft_detail = "low"})
	var scene := HomeScene.new(id)
	root.add_child(scene)
	var glider := "mega-stick-glider"
	_expect(scene._stage_detached(glider, "azure_circuit", Time.get_ticks_usec() + 4000000),
		"predict a different airframe without its frame library")
	root.remove_child(scene)
	Detail.apply(self, {aircraft_detail = "balanced"})
	root.add_child(scene)
	_expect(scene.airplane.root.has_meta("frame_library")
		and not scene.airplane.root.has_meta("covering_shadow_dirty"),
		"retained Low Home catches up on a cold return to Balanced")
	_expect(not scene.warm_detached_preview() and not scene.preview_cached(glider, "azure_circuit"),
		"cold frame goes back through resource admission instead of loading on idle attach")
	Detail.apply(self, {aircraft_detail = "low"})
	_expect(scene.show_aircraft(id, "clear_film"), "parked transparent biplane")
	var low: Dictionary = scene._preview_geometry[scene._shown_key].shape
	var balanced_triangles := 0
	for level in ["full", "balanced", "low"]:
		Detail.apply(self, {aircraft_detail = level})
		var shape: Dictionary = scene._preview_geometry[scene._shown_key].shape
		if level == "balanced": balanced_triangles = shape.triangles
		var cue: Dictionary = scene._shadow.get_meta("projected_shadow_geometry")
		var count: int = cue.get("pending_triangles", cue.triangles)
		_expect(count == shape.triangles and (count == low.triangles) == (level == "low"),
			"parked silhouette tracks the active covering on " + level)
	_expect(scene._stage_detached(id, "azure_circuit", Time.get_ticks_usec() + 4000000),
		"stage a second finish off-tree at Low")
	Detail.apply(self, {aircraft_detail = "balanced"})
	_expect(scene.warm_detached_preview() and scene.show_aircraft(id, "azure_circuit"),
		"attach and select the staged finish at Balanced")
	var wing := scene.airplane.root.find_child("film_wing_left", true, false) as MeshInstance3D
	var frame := scene.airplane.root.find_child("frame_wing_left", true, false) as MeshInstance3D
	_expect(frame != null and frame.visible and frame.visibility_range_end == 18.0
		and not Shadow.surface_casts(wing, 0), "staged film and frame catch up before display")
	_expect(scene._preview_geometry[scene._shown_key].shape.triangles == balanced_triangles,
		"staged shadow agrees with live Balanced covering")
	root.remove_child(scene)
	Detail.apply(self, {aircraft_detail = "low"})
	root.add_child(scene)
	_expect(Shadow.surface_casts(wing, 0) and scene._preview_geometry[scene._shown_key].shape.triangles == low.triangles,
		"retained Home restores opaque film and its shadow after an off-tree change")
	var geometry := HomeScene.PreviewGeometry.new()
	root.add_child(geometry)
	scene.preview_geometry = geometry
	scene.preview_stage.connect(func(_generation: int, stage: String) -> void:
		if stage == "after_build_wait":
			Detail.apply(self, {aircraft_detail = "balanced"}))
	scene.request_aircraft(id, "solar_racer")
	for i in 30:
		if not scene.preview_pending: break
		await process_frame
	_expect(Detail.level() == "balanced" and scene.preview_state() == "ready"
		and scene.airplane.root.get_meta("vehicle_paint", "") == "solar_racer"
		and scene._preview_geometry[scene._shown_key].shape.triangles == balanced_triangles,
		"detail changes between build and commit update the candidate and shadow together")
	scene.free()
	geometry.free()


func _variant(id: String) -> void:
	_expect(Builder.stock_livery_choices(id).size() == 4 + ORIGINALS.size() and Builder.resolve_livery(id, "azure_circuit") == "azure_circuit"
		and Builder.resolve_livery(id, "solar_racer") == "solar_racer", id + " stock picker")
	Detail.apply(self, {aircraft_detail = "low"})
	var model := Builder.build(id, NAN, {}, "azure_circuit")
	_expect(not model.is_empty(), id + " builds")
	if model.is_empty(): return
	var plane: Node3D = model.root
	root.add_child(plane)
	var wing := plane.find_child("film_wing_left", true, false) as MeshInstance3D
	var atlas := plane.find_child("mesh_wing_left", true, false) as MeshInstance3D
	# Home passes the visual variant ID when deciding whether a parked model
	# can change paint in place. Rest-space shaders require a fresh build.
	_expect(not Paint.can_repaint(plane, id, ""), id + " switch from shader to Ruby")
	_expect(not Paint.repaint_parked(plane, id, "solar_racer")
		and plane.get_meta("vehicle_paint") == "azure_circuit", id + " keep current preview until rebuild")
	_expect(wing.visible and not atlas.visible and not plane.has_meta("frame_library")
		and Shadow.surface_casts(wing, 0), id + " low uses only opaque film")
	_expect(Paint.resource_paths(id, "azure_circuit").size() == 2, id + " low preloads no wood")
	var paint_transform: Transform3D = wing.get_active_material(0).get_shader_parameter("paint_to_model")
	_expect(absf(paint_transform.origin.y + model.model_manifest.datum.model_y_thrust) < 0.0001, id + " stripe datum")
	var low_identity: String = plane.get_meta("covering_sha256")
	Detail.apply(self, {aircraft_detail = "balanced"})
	for path in Paint.resource_paths(id, "solar_racer"):
		_expect(Costs.estimate_source(path, {}) > 0, id + " Home charge " + path)
	var frame := plane.find_child("frame_wing_left", true, false) as MeshInstance3D
	_expect(frame != null and frame.visible and frame.visibility_range_end == 18.0
		and frame.get_meta("extras") == atlas.get_meta("extras") and Shadow.surface_casts(frame, 0)
		and not Shadow.surface_casts(wing, 0), id + " clear film keeps structural shadows")
	_expect(wing.get_active_material(0).get_shader_parameter("fine_detail") == true, id + " restores trim")
	_expect(low_identity != plane.get_meta("covering_sha256"), id + " cache knows assembly")
	var count := 16 if id == "mega-stick-biplane" else 11
	_expect(plane.find_children("film_*", "MeshInstance3D", true, false).size() == count
		and plane.find_children("frame_*", "MeshInstance3D", true, false).size() == count, id + " batches")
	Detail.apply(self, {aircraft_detail = "full"})
	_expect(frame.visibility_range_end == 0.0, id + " full retains detail")
	_trim_tiers(plane, wing, frame, id)
	var ruby := Builder.build(id)
	var second := ruby.root.find_child("film_wing_left", true, false) as MeshInstance3D
	_expect(not Paint.can_repaint(ruby.root, id, "azure_circuit"), id + " switch from Ruby to shader")
	_expect(second.mesh == wing.mesh and second.get_active_material(0) is StandardMaterial3D
		and not Shadow.surface_casts(second, 0), id + " immutable geometry, independent paint")
	_expect(Paint.apply(plane, id, "solar_racer").ok and wing.get_active_material(0).get_shader_parameter("part") == 1
		and not Shadow.surface_casts(wing, 0), id + " solar")
	_original_paints(plane, wing, id)
	_abisal(plane, wing, frame, id)
	_expect(Paint.apply(plane, id).ok and wing.get_active_material(0) is StandardMaterial3D
		and wing.get_active_material(0) != second.get_active_material(0)
		and not Shadow.surface_casts(wing, 0), id + " factory restore after detail change")
	ruby.root.free()
	_geometry(model, id)
	if id == "mega-stick-biplane":
		var wreck := Wreck.new()
		root.add_child(wreck)
		_expect(wreck.prepare(plane), id + " crash sections")
		wreck.free()
	Detail.apply(self, {aircraft_detail = "low"})
	_expect(not frame.visible and Shadow.surface_casts(wing, 0), id + " live return to opaque")
	plane.free()


func _trim_tiers(plane: Node3D, wing: MeshInstance3D, frame: MeshInstance3D, id: String) -> void:
	var previous := SkinQuality.mode
	for tier: String in ["low", "medium", "high"]:
		SkinQuality.mode = tier
		_expect(Paint.apply(plane, id, "azure_circuit").ok, id + " install " + tier)
		# A new preference only affects future builds. The airframe may change live.
		SkinQuality.mode = SkinQuality.FOLLOW
		for aircraft: String in ["low", "balanced", "full"]:
			Detail.apply(self, {aircraft_detail = aircraft})
			_expect(wing.get_active_material(0).get_shader_parameter("fine_detail") == (tier != "low")
				and frame.visible == (aircraft != "low") and Shadow.surface_casts(wing, 0) == (aircraft == "low"),
				id + " trim " + tier + " with airframe " + aircraft)
	SkinQuality.mode = previous


func _original_paints(plane: Node3D, wing: MeshInstance3D, id: String) -> void:
	var template := load("res://assets/vehicle-paints/mega-stick/original.tres") as ShaderMaterial
	var aileron := plane.find_child("film_aileron_left", true, false) as MeshInstance3D
	var rudder := plane.find_child("film_rudder", true, false) as MeshInstance3D
	var frame := plane.find_child("frame_wing_left", true, false) as MeshInstance3D
	var solid := Builder.build(id, NAN, {}, "classic_red")
	_expect(not solid.root.has_meta("frame_library") and Paint.resource_paths(id, "classic_red").size() == 2,
		id + " opaque finish skips timber even on Full")
	_expect(Paint.apply(solid.root, id, "clear_film").ok and solid.root.has_meta("frame_library"),
		id + " repaint loads timber on demand")
	solid.root.free()
	for skin: String in ORIGINALS:
		var label := id + " " + skin
		_expect(Builder.resolve_livery(id, skin) == skin and Paint.apply(plane, id, skin).ok, label)
		_expect(frame.visible == (skin != "classic_red"), label + " repaint updates timber visibility")
		var film := wing.get_active_material(0) as ShaderMaterial
		var cut: Vector4 = film.get_shader_parameter("cut")
		_expect(cut.x == 1 and cut == aileron.get_active_material(0).get_shader_parameter("cut")
			and rudder.get_active_material(0).get_shader_parameter("cut").x == 3, label + " shared wing coordinates")
		_expect((cut.w > 1.0) == (id == "mega-stick-glider") and signf(cut.z) == float(
			{"mega-stick-forward-sweep": -1, "mega-stick-aft-sweep": 1}.get(id, 0)), label + " span and sweep")
		if id == "mega-stick-biplane":
			var upper := plane.find_child("film_wing_upper", true, false) as MeshInstance3D
			var upper_cut: Vector4 = upper.get_active_material(0).get_shader_parameter("cut")
			_expect(absf((upper_cut.y - cut.y) * 0.206 - 0.1147) < 0.0001, label + " stagger")
			_expect(upper.mesh.get_surface_count() == 2 and upper.get_active_material(1).resource_name == "MS_struts"
				and Shadow.surface_casts(upper, 1) and not Shadow.casting_faces(upper).is_empty(),
				label + " solid upper wing supports cast a shadow")
		Detail.apply(self, {aircraft_detail = "low"})
		_expect(film.shader == template.get_meta("low_shader") and Shadow.surface_casts(wing, 0), label + " opaque Low")
		Detail.apply(self, {aircraft_detail = "full"})
		var opaque := skin == "classic_red"
		_expect(film.shader == (template.get_meta("low_shader") if opaque else template.shader)
			and Shadow.surface_casts(wing, 0) == opaque and film.get_shader_parameter("cut") == cut
			and film.get_shader_parameter("part") == ORIGINALS[skin], label + " restore finish")


func _abisal(plane: Node3D, wing: MeshInstance3D, frame: MeshInstance3D, id: String) -> void:
	var previous := SkinQuality.mode
	var fresh := Builder.build(id, NAN, {}, "abisal")
	_expect(fresh.root.get_meta("vehicle_paint") == "abisal" and not fresh.root.has_meta("frame_library"),
		id + " opaque Abisal starts without timber")
	root.add_child(fresh.root)
	var rotor := preload("res://render/propeller_blur.gd").attach(fresh, null, fresh.root)
	_expect(rotor != null, id + " three-blade blur")
	if rotor != null:
		var original := rotor._originals[0].get_active_material(0) as ShaderMaterial
		rotor.update(600.0)
		var blade := rotor._fade_materials[0] as ShaderMaterial
		var disc := rotor._disc_materials[0] as ShaderMaterial
		_expect(blade != null and disc != null and blade.shader == disc.shader
			and blade.shader != original.shader and Shadow.material_casts(original)
			and blade.get_shader_parameter("paint_to_pivot") == original.get_shader_parameter("paint_to_pivot")
			and disc.get_shader_parameter("swept_disc") and is_equal_approx(blade.get_shader_parameter("rotor_opacity"), 0.5),
			id + " radial tip gradient survives partial blur")
	fresh.root.free()
	var aileron := plane.find_child("film_aileron_left", true, false) as MeshInstance3D
	var prop := plane.find_child("mesh_propeller", true, false) as MeshInstance3D
	for tier: String in SkinQuality.TIERS:
		SkinQuality.mode = tier
		var label := id + " Abisal " + tier
		var paths := Paint.resource_paths(id, "abisal")
		var base := "res://assets/vehicle-paints/mega-stick/abisal_"
		var pigment := base + ("high.png" if tier == "high" else "color.png")
		_expect(paths.size() == (5 if tier == "low" else 6) and pigment in paths
			and ((base + "signals.png") in paths) == (tier != "low"), label + " exact preload")
		_expect(Paint.apply(plane, id, "abisal").ok and not frame.visible, label + " install")
		var film := wing.get_active_material(0) as ShaderMaterial
		var color := film.get_shader_parameter("albedo_texture") as Texture2D
		var signals := film.get_shader_parameter("detail_texture") as Texture2D
		_expect(color != null and color.resource_path == pigment and color.get_width() == (4096 if tier == "high" else 2048)
			and (signals != null) == (tier != "low") and film.get_shader_parameter("fine_detail") == (signals != null),
			label + " maps")
		var flap := aileron.get_active_material(0) as ShaderMaterial
		_expect(flap.get_shader_parameter("cut") == film.get_shader_parameter("cut")
			and flap.get_shader_parameter("albedo_texture") == color, label + " shared chart")
		_expect(prop.get_active_material(0).has_meta("rotor_fade"), label + " two-tone blur")
		for level in ["low", "balanced", "full"]:
			Detail.apply(self, {aircraft_detail = level})
			_expect(not frame.visible and Shadow.surface_casts(wing, 0)
				and film.get_shader_parameter("fine_detail") == (tier != "low"), label + " opaque " + level)
	SkinQuality.mode = previous
	_expect(Paint.apply(plane, id, "clear_film").ok and frame.visible and not Shadow.surface_casts(wing, 0)
		and not prop.get_active_material(0).has_meta("rotor_fade"), id + " restore transparent film and prop")


func _geometry(model: Dictionary, id: String) -> void:
	var angle := float({"mega-stick-forward-sweep": -5.0, "mega-stick-aft-sweep": 7.5}.get(id, 0.0))
	var slope := tan(deg_to_rad(angle))
	var plane: Node3D = model.root
	var core := plane.find_child("film_core", true, false) as MeshInstance3D
	var high := id in ["mega-stick", "mega-stick-glider"]
	var tank := Vector3(0, -0.074 if high else 0.042, -0.15 if high else -0.18)
	for direction: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.DOWN, Vector3.FORWARD]:
		_expect(_hits(core.mesh, tank, direction), id + " covered tank bay " + str(direction))
	var rudder := plane.find_child("film_rudder", true, false) as MeshInstance3D
	var horn := Vector3(0, -0.027 if high else 0.089, 1.19 if high else 1.163)
	_expect(_hits(rudder.mesh, horn, Vector3.RIGHT) and _hits(rudder.mesh, horn, Vector3.LEFT),
		id + " rudder horn plates close both sides")
	if high:
		# Just aft of the high wing, the keel reaches 143 mm below the datum.
		_expect(_hits(core.mesh, Vector3(0, -0.143, 0.43), Vector3.DOWN), id + " film encloses keel")
	var aft := Vector3(0, -0.064 if high else 0.052, 1.08)
	_expect(_hits(core.mesh, aft, Vector3.BACK), id + " film closes tail post")
	for z: float in [0.48, 0.57, 0.72, 0.85, 0.96]:
		var center := Vector3(0, -0.070 if high else 0.046, z)
		for direction: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN]:
			_expect(_hits(core.mesh, center, direction), "%s fuselage at %.2f toward %s" % [id, z, direction])
	var tail := plane.find_child("film_horizontal_tail", true, false) as MeshInstance3D
	for side: String in ["left", "right"]:
		var direction := -1.0 if side == "left" else 1.0
		var fixed := plane.find_child("film_wing_" + side, true, false) as MeshInstance3D
		var reach := 1.53 if id == "mega-stick-glider" else 1.03
		_expect(absf(fixed.get_aabb().size.x - reach) < 0.001, id + " source span " + side)
		for x: float in [0.19, 0.47, reach - 0.26, reach - 0.05]:
			for z: float in [0.06, 0.17, 0.28]:
				_expect(_covered(fixed.mesh, direction * x, z + slope * x), id + " wing " + side)
		for x: float in [0.11, 0.23, 0.30]:
			_expect(_covered(tail.mesh, direction * x, 0.99), id + " stabilizer " + side)
	Imported.apply_surfaces(model, {aileron_left = 15.0, aileron_right = 15.0})
	Imported.set_visual_surfaces(model, {flap_left = 15.0, flap_right = 15.0})
	Imported.set_flaps(model, 15.0)
	for key: String in model.hinges:
		if not (key.begins_with("aileron") or key.begins_with("flap")): continue
		var sheet := plane.find_child("film_" + key, true, false) as MeshInstance3D
		var hinge: Dictionary = model.hinges[key]
		var axis: Vector3 = hinge.axis
		var motion: Transform3D = hinge.node.transform * sheet.transform
		var leading := INF
		var trailing := -INF
		for point: Vector3 in sheet.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var chord := point.z - absf(point.x) * slope
			leading = minf(leading, chord)
			trailing = maxf(trailing, chord)
		_expect(absf(trailing - leading - 0.10218) < 0.002, id + " Blender chord " + key)
		var box := sheet.get_aabb()
		for x: float in [box.position.x, box.end.x]:
			var nose := Vector3(x, hinge.pivot.y, leading + absf(x) * slope)
			var edge := nose + Vector3.BACK * 0.10218
			var rise := ((motion * edge).y - edge.y) * (1.0 if key.begins_with("aileron") else -1.0)
			_expect(nose.distance_to(motion * nose) < 0.001 and rise > 0.023 and absf(axis.y) < 0.001,
				id + " leading edge holds through travel " + key)


func _covered(mesh: Mesh, x: float, z: float) -> bool:
	return _hits(mesh, Vector3(x, 1, z), Vector3.DOWN)


func _hits(mesh: Mesh, origin: Vector3, direction: Vector3) -> bool:
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		if Geometry3D.ray_intersects_triangle(origin, direction, faces[i], faces[i+1], faces[i+2]) != null:
			return true
	return false
